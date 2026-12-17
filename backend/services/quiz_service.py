from ..extensions import get_db_connection
from .. import create_app
import pymysql
from flask import session, request
from datetime import datetime, timedelta
import uuid
import random
from wtforms import StringField, SelectField, SubmitField
from wtforms.validators import DataRequired
import os
from . import semantic_service


def submit_student_quiz(token, student_id, answers, attempt_id=None):
    """
    Calculates score, updates/creates the attempt in quiz_attempt & student_quiz_attempt,
    and records per-question selections in attempt_response for result review and analytics.
    """
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        cursor.execute("SELECT id FROM quizzes WHERE quiz_token = %s", (token,))
        quiz = cursor.fetchone()
        if not quiz:
            raise ValueError("Quiz not found for token")

        quiz_id = quiz['id']
        score = 0
        response_data = []

        if isinstance(answers, dict):
            for q_id, selected_opt in answers.items():
                try:
                    qid_int = int(q_id)
                except (ValueError, TypeError):
                    continue

                cursor.execute(
                    """
                    SELECT am.id AS option_id, am.option_text, am.is_correct, qb.marks
                    FROM question_bank qb
                    LEFT JOIN answer_map am ON qb.id = am.question_id
                    WHERE qb.id = %s
                    """,
                    (qid_int,)
                )
                rows = cursor.fetchall() or []
                matched_opt_id = None
                marks_awarded = 0

                for r in rows:
                    is_match = (
                        str(r.get('option_id')) == str(selected_opt)
                        or str(r.get('option_text')) == str(selected_opt)
                    )
                    if is_match:
                        matched_opt_id = r.get('option_id')
                        if r.get('is_correct') in (1, '1', True, b'\x01'):
                            marks_awarded = int(r.get('marks') or 1)
                            score += marks_awarded
                        break

                response_data.append((qid_int, matched_opt_id, marks_awarded))

        if not attempt_id:
            cursor.execute(
                """
                SELECT attempt_id FROM student_quiz_attempt
                WHERE student_id = %s AND quiz_id = %s
                ORDER BY attempt_id DESC LIMIT 1
                """,
                (student_id, quiz_id)
            )
            row = cursor.fetchone()
            attempt_id = row['attempt_id'] if row else None

        if attempt_id:
            cursor.execute(
                """
                UPDATE quiz_attempt
                SET total_score = %s,
                    submit_time = NOW(),
                    attempt_status = 'Submitted',
                    is_submitted = 1,
                    student_id = COALESCE(student_id, %s),
                    quiz_id = COALESCE(quiz_id, %s)
                WHERE attempt_id = %s
                """,
                (score, student_id, quiz_id, attempt_id)
            )
            if response_data:
                cursor.execute("DELETE FROM attempt_response WHERE attempt_id = %s", (attempt_id,))
        else:
            cursor.execute(
                """
                INSERT INTO quiz_attempt (
                    start_time, submit_time, total_score, is_published,
                    attempt_status, is_submitted, student_id, quiz_id
                )
                VALUES (NOW(), NOW(), %s, 0, 'Submitted', 1, %s, %s)
                """,
                (score, student_id, quiz_id)
            )
            attempt_id = cursor.lastrowid
            cursor.execute(
                "INSERT INTO student_quiz_attempt (student_id, quiz_id, attempt_id) VALUES (%s, %s, %s)",
                (student_id, quiz_id, attempt_id)
            )

        for q_id, real_opt_id, marks in response_data:
            cursor.execute(
                """
                INSERT INTO attempt_response (attempt_id, question_id, selected_option_id, marks_awarded)
                VALUES (%s, %s, %s, %s)
                """,
                (attempt_id, q_id, real_opt_id, marks)
            )

        conn.commit()
        return {"attempt_id": attempt_id, "score": score}
    except Exception:
        conn.rollback()
        raise
    finally:
        cursor.close()
        conn.close()


def publish_quiz_results(attempt_ids):
    if not attempt_ids:
        return False
    conn = get_db_connection()
    cursor = conn.cursor()
    try:
        clean_ids = [int(aid) for aid in attempt_ids if aid is not None]
        if not clean_ids:
            return False
        placeholders = ', '.join(['%s'] * len(clean_ids))
        cursor.execute(
            f"UPDATE quiz_attempt SET is_published = 1 WHERE attempt_id IN ({placeholders})",
            tuple(clean_ids)
        )
        conn.commit()
        return True
    except Exception as e:
        conn.rollback()
        print(f"Error publishing quiz results: {e}")
        return False
    finally:
        cursor.close()
        conn.close()


# 1. Fetch Teacher's Courses
def get_courses_for_teacher(teacher_id):
    print(f"\n==========================================")
    print(f"DEBUG: Querying database for Teacher ID: {teacher_id}")

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = """
            SELECT DISTINCT c.id, c.course_name
            FROM course c
            JOIN semester_course sc ON c.id = sc.course_id
            JOIN department_semester ds ON sc.semester_id = ds.semester_id
            JOIN teacher_course_division tcd ON c.id = tcd.course_id
            WHERE tcd.teacher_id = %s
              AND tcd.is_active = 1
              AND sc.is_active = 1
            ORDER BY c.course_name ASC
        """
        cursor.execute(sql, (teacher_id,))
        results = cursor.fetchall()
        if not results:
            print(f"⚠️ DEBUG: MySQL returned 0 records! Check junction table entries for teacher {teacher_id}.")
        else:
            print(f"✅ DEBUG: Successfully fetched {len(results)} course(s) from MySQL:")
            print(results)
        print(f"==========================================\n")

        return results
    except Exception as e:
        print(f"Error fetching teacher courses: {e}")
        return []
    finally:
        cursor.close()
        conn.close()


# 2. Add a New Question
def insert_question(form_data, teacher_id):
    conn = get_db_connection()
    cursor = conn.cursor()

    DEFAULT_TYPE = "MCQ"
    unit_value = int(form_data.get('unit', 1))
    DEFAULT_MARKS = int(form_data.get('marks', 1))

    course_id = form_data.get('course_id')
    if not course_id:
        raise ValueError("Course ID is required to add a question.")

    try:
        sql_insert_question = """
            INSERT INTO question_bank (question_txt, question_type, unit, marks)
            VALUES (%s, %s, %s, %s)
        """
        cursor.execute(sql_insert_question, (
            form_data['text'],
            DEFAULT_TYPE,
            unit_value,
            DEFAULT_MARKS,
        ))
        new_question_id = cursor.lastrowid

        sql_insert_options = """
            INSERT INTO answer_map (question_id, option_text, is_correct)
            VALUES (%s, %s, %s)
        """

        if 'options' in form_data and form_data['options'] and isinstance(form_data['options'][0], dict):
            for opt in form_data['options']:
                cursor.execute(sql_insert_options, (
                    new_question_id,
                    opt['text'],
                    1 if opt['isCorrect'] else 0
                ))
        else:
            correct_index = int(form_data.get('correct_index', -1))
            for index, option_text in enumerate(form_data.get('options', [])):
                is_correct_flag = 1 if index == correct_index else 0
                cursor.execute(sql_insert_options, (new_question_id, option_text, is_correct_flag))

        sql_link_creator = "INSERT INTO question_employee (question_id, employee_id) VALUES (%s, %s)"
        cursor.execute(sql_link_creator, (new_question_id, teacher_id))

        sql_link_course = "INSERT INTO question_course (question_id, course_id) VALUES (%s, %s)"
        cursor.execute(sql_link_course, (new_question_id, course_id))

        conn.commit()
    except Exception as e:
        conn.rollback()
        print(f"Database error: {e}")
        raise
    finally:
        cursor.close()
        conn.close()


# 3. Fetch All Questions (Creator Scope)
def fetch_questions(employee_id, fetch_scope='creator', course_id=None):
    """Fetches questions created by an employee. If course_id is provided, filters by course."""
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)

    if not employee_id and fetch_scope == 'creator':
        return {}

    try:
        emp_id = employee_id
        if course_id:
            select_clause = """
                SELECT 
                    qb.id AS question_id,
                    qb.question_txt,
                    qb.unit, 
                    am.id AS option_id,
                    am.option_text,
                    am.is_correct
                FROM question_bank qb
                JOIN answer_map am ON qb.id = am.question_id
                JOIN question_employee qe ON qb.id = qe.question_id
                JOIN question_course qc ON qb.id = qc.question_id
                WHERE
                    qe.employee_id = %s 
                    AND qc.course_id = %s
                ORDER BY qb.id DESC
            """
            cursor.execute(select_clause, (emp_id, course_id))
        else:
            select_clause = """
                SELECT 
                    qb.id AS question_id,
                    qb.question_txt,
                    qb.unit, 
                    am.id AS option_id,
                    am.option_text,
                    am.is_correct
                FROM question_bank qb
                LEFT JOIN answer_map am ON qb.id = am.question_id
                JOIN question_employee qe ON qb.id = qe.question_id
                WHERE qe.employee_id = %s
                ORDER BY qb.id DESC
            """
            cursor.execute(select_clause, (emp_id,))
        results = cursor.fetchall()
    except Exception as e:
        print(f"Query failed to execute: {e}")
        return {}
    finally:
        cursor.close()
        conn.close()
    questions_with_options = {}
    for row in results:
        q_id = row['question_id']

        if q_id not in questions_with_options:
            questions_with_options[q_id] = {
                'question_id': q_id,
                'question_txt': row['question_txt'],
                'unit': row['unit'],
                'options': []
            }
        questions_with_options[q_id]['options'].append({
            'option_id': row['option_id'],
            'option_text': row['option_text'],
            'is_correct': row['is_correct']
        })
    return questions_with_options


# 4. Update Question
def update_question(question_id, data):
    """Updates the question text and re-saves all options/answers in a transaction.
    Also updates the question->course mapping if 'course_id' is provided in the payload."""
    conn = get_db_connection()
    cursor = conn.cursor()

    sql_update_question = """
        UPDATE question_bank SET question_txt = %s, unit = %s WHERE id = %s
    """
    sql_delete_options = """
        DELETE FROM answer_map WHERE question_id = %s
    """
    sql_insert_options = """
        INSERT INTO answer_map (question_id, option_text, is_correct)
        VALUES (%s, %s, %s)
    """
    sql_delete_qc = """
        DELETE FROM question_course WHERE question_id = %s
    """
    sql_insert_qc = """
        INSERT INTO question_course (question_id, course_id) VALUES (%s, %s)
    """

    try:
        conn.begin()
        unit_value = int(data.get('unit', 1))
        cursor.execute(sql_update_question, (data['text'], unit_value, question_id))
        cursor.execute(sql_delete_options, (question_id,))

        correct_index = int(data.get('correct_index', -1))
        for index, option_text in enumerate(data['options']):
            if not option_text.strip():
                continue
            is_correct_flag = 1 if index == correct_index else 0
            cursor.execute(sql_insert_options, (
                question_id,
                option_text,
                is_correct_flag,
            ))

        if 'course_id' in data and data['course_id']:
            cursor.execute(sql_delete_qc, (question_id,))
            cursor.execute(sql_insert_qc, (question_id, data['course_id']))

        conn.commit()
        return True
    except Exception as e:
        conn.rollback()
        print(f"Database error during question update: {e}")
        return False
    finally:
        cursor.close()
        conn.close()


# 6. Fetch Questions by Course ID
def fetch_questions_by_course(course_id):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = """
            SELECT 
                qb.id AS question_id,
                qb.question_txt,
                qb.unit,
                qb.marks,
                qb.question_type,
                qb.bloom_level,
                am.id AS option_id,
                am.option_text,
                am.is_correct
            FROM question_bank qb
            LEFT JOIN answer_map am ON qb.id = am.question_id
            JOIN question_course qc ON qb.id = qc.question_id
            WHERE qc.course_id = %s
            ORDER BY qb.id DESC
        """
        cursor.execute(sql, (course_id,))
        results = cursor.fetchall()

        questions = {}
        for row in results:
            q_id = row['question_id']
            if q_id not in questions:
                questions[q_id] = {
                    'id': q_id,
                    'question_id': q_id,
                    'question_txt': row['question_txt'],
                    'unit': str(row['unit']),
                    'marks': row['marks'] or 1,
                    'question_type': row['question_type'] or 'Descriptive',
                    'bloom_level': row['bloom_level'] or 'Understand',
                    'options': []
                }
            if row['option_text']:
                questions[q_id]['options'].append({
                    'option_id': row['option_id'],
                    'option_text': row['option_text'],
                    'is_correct': bool(row['is_correct'])
                })
        return list(questions.values())
    except Exception as e:
        print(f"Error fetching bank questions: {e}")
        return []
    finally:
        cursor.close()
        conn.close()


# 7. Delete Question
def delete_question(question_id):
    conn = get_db_connection()
    cursor = conn.cursor()

    sql_delete_answer_map = "DELETE FROM answer_map WHERE question_id = %s"
    sql_delete_question_employee = "DELETE FROM question_employee WHERE question_id = %s"
    sql_delete_question_course = "DELETE FROM question_course WHERE question_id = %s"
    sql_delete_question_bank = "DELETE FROM question_bank WHERE id = %s"
    sql_delete_quiz_questions_generated = "DELETE FROM quiz_questions_generated WHERE question_id = %s"

    try:
        cursor.execute(sql_delete_answer_map, (question_id,))
        cursor.execute(sql_delete_question_employee, (question_id,))
        cursor.execute(sql_delete_question_course, (question_id,))
        cursor.execute(sql_delete_quiz_questions_generated, (question_id,))
        cursor.execute(sql_delete_question_bank, (question_id,))

        print(f"Deleted question ID: {question_id} and its related data.")
        conn.commit()
        return True
    except Exception as e:
        conn.rollback()
        print(f"Delete error: {e}")
        return False
    finally:
        cursor.close()
        conn.close()


# 8. Generate and Save Quiz
def generate_and_save_quiz(teacher_id, course_id, teacher_name, selected_units=None, num_questions=10, similarity_threshold=0.80):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql_context = """
            SELECT 
                s.school_name,
                p.program_name,
                d.dept_name,
                sc.semester_id,
                c.course_name
            FROM course c
            JOIN semester_course sc ON c.id = sc.course_id
            JOIN department_semester ds ON sc.semester_id = ds.semester_id
            JOIN department d ON ds.dept_id = d.id
            JOIN dept_program dp ON d.id = dp.dept_id
            JOIN program p ON dp.program_id = p.id
            JOIN school s ON p.school_id = s.id
            WHERE c.id = %s 
            LIMIT 1
        """
        cursor.execute(sql_context, (course_id,))
        meta = cursor.fetchone()

        target_count = int(num_questions)

        base_query = """
            SELECT DISTINCT qb.id, qb.question_txt, qb.semantic_vector
            FROM question_bank qb
            JOIN question_employee qe ON qb.id = qe.question_id
            JOIN question_course qc ON qb.id = qc.question_id
            JOIN answer_map am ON qb.id = am.question_id
            WHERE qe.employee_id = %s 
              AND qc.course_id = %s 
              AND qb.question_type = 'MCQ'
        """
        params = [teacher_id, course_id]

        if selected_units and len(selected_units) > 0:
            placeholders = ', '.join(['%s'] * len(selected_units))
            base_query += f" AND qb.unit IN ({placeholders})"
            params.extend(selected_units)

        base_query += " ORDER BY RAND()"
        cursor.execute(base_query, tuple(params))
        candidate_pool = cursor.fetchall()

        if not candidate_pool:
            fallback_query = """
                SELECT DISTINCT qb.id, qb.question_txt, qb.semantic_vector
                FROM question_bank qb
                JOIN question_course qc ON qb.id = qc.question_id
                JOIN answer_map am ON qb.id = am.question_id
                WHERE qc.course_id = %s 
                  AND qb.question_type = 'MCQ'
            """
            fallback_params = [course_id]

            if selected_units and len(selected_units) > 0:
                placeholders = ', '.join(['%s'] * len(selected_units))
                fallback_query += f" AND qb.unit IN ({placeholders})"
                fallback_params.extend(selected_units)

            fallback_query += " ORDER BY RAND()"
            cursor.execute(fallback_query, tuple(fallback_params))
            candidate_pool = cursor.fetchall()

        if not candidate_pool:
            return None

        selected_questions = []
        selected_vectors = []
        skipped_count = 0

        for cand in candidate_pool:
            if len(selected_questions) >= target_count:
                break

            vec = semantic_service.get_or_compute_embedding(
                cursor,
                cand['id'],
                cand['question_txt'],
                cand.get('semantic_vector')
            )

            is_dup, matched_id, score = semantic_service.is_semantic_duplicate(
                vec,
                selected_vectors,
                threshold=similarity_threshold
            )

            if is_dup:
                skipped_count += 1
                print(f"[SemanticDedup] Skipped Q#{cand['id']} (similarity {score:.2f} with Q#{matched_id})")
                continue

            selected_questions.append(cand)
            selected_vectors.append({"id": cand['id'], "vector": vec})

        if not selected_questions:
            return None

        school_name = meta['school_name'] if meta else "N/A"
        dept_name = meta['dept_name'] if meta else "N/A"
        prog_name = meta['program_name'] if meta else "N/A"
        sem_name = f"Semester {meta['semester_id']}" if meta else "N/A"
        course_name = meta['course_name'] if meta else "N/A"
        print(f"DEBUG: Generating quiz for Course: {course_name} | Selected: {len(selected_questions)} | Semantic Duplicates Skipped: {skipped_count}")

        count = len(selected_questions)

        quiz_token = str(uuid.uuid4())[:12]
        frontend_url = os.environ.get('FRONTEND_URL', 'http://localhost:3000')
        quiz_link = f"{frontend_url}/take-quiz/{quiz_token}"

        insert_quiz = """
            INSERT INTO quizzes (
                teacher_id, course_id, quiz_title, quiz_link, quiz_token, quiz_status, total_questions,
                teacher, school, department, program, semester, course
            )
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
        """
        cursor.execute(insert_quiz, (
            teacher_id,
            course_id,
            f"Quiz: {course_name}",
            quiz_link,
            quiz_token,
            "Active",
            count,
            teacher_name,
            school_name,
            dept_name,
            prog_name,
            sem_name,
            course_name
        ))
        quiz_id = cursor.lastrowid

        for q in selected_questions:
            cursor.execute(
                "INSERT INTO quiz_questions_generated (quiz_id, question_id) VALUES (%s, %s)",
                (quiz_id, q['id'])
            )

        conn.commit()
        return {
            "id": quiz_id,
            "quiz_link": quiz_link,
            "token": quiz_token,
            "question_count": count,
            "duplicates_skipped": skipped_count
        }
    finally:
        cursor.close()
        conn.close()


# 9. Get Professor Quizzes
def get_professor_quizzes(teacher_id):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = """
            SELECT 
                 q.id, 
                 q.quiz_title, 
                 ua.user_name AS teacher, 
                 q.school, 
                 q.department, 
                 q.program, 
                 q.semester, 
                 q.course, 
                 q.course_id, 
                 q.total_questions, 
                 q.time_limit, 
                 q.quiz_status AS status, 
                 q.quiz_link, 
                 q.quiz_token AS token, 
                 q.start_time,
                 q.end_time,
                 q.created_at,
                 GROUP_CONCAT(d.division SEPARATOR ', ') AS published_divisions
            FROM quizzes q
            LEFT JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
            LEFT JOIN division d ON qscd.division_id = d.id
            LEFT JOIN user_account ua ON q.teacher_id = ua.user_id AND ua.role_id = 2
            WHERE q.teacher_id = %s 
            GROUP BY q.id
            ORDER BY q.created_at DESC
        """
        cursor.execute(sql, (teacher_id,))
        results = cursor.fetchall()

        for row in results:
            if row.get('created_at'):
                row['created_at'] = row['created_at'].isoformat()
            if row.get('start_time'):
                row['start_time'] = row['start_time'].isoformat()
            if row.get('end_time'):
                row['end_time'] = row['end_time'].isoformat()
            if not row.get('published_divisions'):
                row['published_divisions'] = 'Not Assigned'

        return results
    except Exception as e:
        print(f"Error fetching professor quizzes: {e}")
        return []
    finally:
        cursor.close()
        conn.close()


# 10. Get Quiz Preview
def get_quiz_preview_details(token):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        cursor.execute("SELECT id, quiz_title FROM quizzes WHERE quiz_token = %s", (token,))
        quiz = cursor.fetchone()

        if not quiz:
            print(f"DEBUG: Quiz not found for token: {token}")
            return None

        sql = """
            SELECT 
                qb.id as question_id, 
                qb.question_txt, 
                am.option_text, 
                am.is_correct
            FROM quiz_questions_generated qqg
            JOIN question_bank qb ON qqg.question_id = qb.id
            JOIN answer_map am ON qb.id = am.question_id
            WHERE qqg.quiz_id = %s 
        """
        cursor.execute(sql, (quiz['id'],))
        results = cursor.fetchall()
        if not results:
            return {"title": quiz['quiz_title'], "questions": []}
        quiz_data = {"title": quiz['quiz_title'], "questions": {}}
        for row in results:
            q_id = row['question_id']
            if q_id not in quiz_data['questions']:
                quiz_data['questions'][q_id] = {
                    "id": q_id,
                    "text": row['question_txt'],
                    "options": []
                }
            quiz_data['questions'][q_id]['options'].append({
                "text": row['option_text'],
                "is_correct": row['is_correct']
            })

        quiz_data['questions'] = list(quiz_data['questions'].values())
        return quiz_data
    except Exception as e:
        print(f"Error fetching preview: {e}")
        return None
    finally:
        cursor.close()
        conn.close()


# 11. Delete Quiz
def delete_quiz(quiz_id):
    conn = get_db_connection()
    cursor = conn.cursor()
    try:
        cursor.execute("DELETE FROM quiz_semester_course_division WHERE quiz_id = %s", (quiz_id,))
        cursor.execute("DELETE FROM quiz_questions_generated WHERE quiz_id = %s", (quiz_id,))
        cursor.execute("DELETE FROM quizzes WHERE id = %s", (quiz_id,))
        conn.commit()
        return True
    except Exception as e:
        conn.rollback()
        print(f"Error deleting quiz: {e}")
        return False
    finally:
        cursor.close()
        conn.close()


# 12. Get Single Question by ID
def get_question_by_id(question_id):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = """
            SELECT 
                qb.id AS question_id,
                qb.question_txt, 
                qb.unit,
                am.option_text,
                am.is_correct,
                qc.course_id
            FROM question_bank qb
            JOIN answer_map am ON qb.id = am.question_id
            LEFT JOIN question_course qc ON qb.id = qc.question_id
            WHERE qb.id = %s
        """
        cursor.execute(sql, (question_id,))
        results = cursor.fetchall()

        if not results:
            return None
        question_data = {
            'text': results[0]['question_txt'],
            'unit': results[0]['unit'],
            'options': [],
            'correct': '',
            'course_id': results[0].get('course_id') if results[0].get('course_id') else ''
        }
        option_texts = []
        correct_text = None
        for row in results:
            option_texts.append(row['option_text'])
            if row['is_correct'] == 1:
                correct_text = row['option_text']
        while len(option_texts) < 4:
            option_texts.append("")
        question_data['options'] = option_texts
        if correct_text in option_texts:
            correct_index = option_texts.index(correct_text)
            question_data['correct'] = str(correct_index)
        else:
            question_data['correct'] = ''

        return question_data
    except Exception as e:
        print(f"Database error in get_question_by_id: {e}")
        return None
    finally:
        cursor.close()
        conn.close()


# -------------------------------------------------------------------------
# 13. DIVISION PUBLISHING, ANALYTICS & ROSTER MANAGEMENT (AUDIT-SAFE)
# -------------------------------------------------------------------------
def get_divisions_for_publish(teacher_id, course_id):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = """
            SELECT DISTINCT d.id, d.division
            FROM division d
            JOIN teacher_course_division tcd ON d.id = tcd.division_id
            JOIN semester_course sc ON tcd.course_id = sc.course_id
            WHERE tcd.teacher_id = %s
              AND tcd.course_id = %s
              AND tcd.is_active = 1
              AND sc.is_active = 1
            ORDER BY d.division ASC
        """
        cursor.execute(sql, (teacher_id, course_id))
        return cursor.fetchall() or []
    except Exception as e:
        print(f"Error fetching divisions: {e}")
        return []
    finally:
        cursor.close()
        conn.close()


def check_division_schedule_conflict(division_ids, start_time, end_time, current_quiz_id=None):
    if isinstance(start_time, str):
        start_time = start_time.replace('T', ' ').strip() or None
    if isinstance(end_time, str):
        end_time = end_time.replace('T', ' ').strip() or None
    if not start_time or not end_time or not division_ids:
        return False, None

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        format_strings = ', '.join(['%s'] * len(division_ids))
        sql = f"""
            SELECT d.division, q.quiz_title, q.start_time, q.end_time
            FROM quizzes q
            JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
            JOIN division d ON qscd.division_id = d.id
            WHERE qscd.division_id IN ({format_strings})
              AND q.quiz_status = 'Published'
              AND q.start_time < %s
              AND q.end_time > %s
        """
        params = list(division_ids) + [end_time, start_time]
        if current_quiz_id:
            sql += " AND q.id != %s"
            params.append(current_quiz_id)
        sql += " LIMIT 1"
        cursor.execute(sql, tuple(params))
        conflict = cursor.fetchone()
        if conflict:
            return True, conflict['division']
        return False, None
    except Exception as e:
        print(f"Error checking schedule conflict: {e}")
        return False, None
    finally:
        cursor.close()
        conn.close()


def publish_quiz_to_divisions(quiz_id, time_limit, division_ids, quiz_title, start_time=None, end_time=None):
    if isinstance(start_time, str):
        start_time = start_time.replace('T', ' ').strip() or None
    if isinstance(end_time, str):
        end_time = end_time.replace('T', ' ').strip() or None

    if start_time and end_time:
        has_conflict, conflict_div = check_division_schedule_conflict(
            division_ids, start_time, end_time, current_quiz_id=quiz_id
        )
        if has_conflict:
            return False, f"Schedule conflict: Division {conflict_div} already has a quiz scheduled during this time window."

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        cursor.execute("SELECT course_id FROM quizzes WHERE id = %s", (quiz_id,))
        quiz_row = cursor.fetchone()
        if not quiz_row:
            return False, "Quiz not found."
        course_id = quiz_row['course_id']

        cursor.execute("""
            SELECT semester_id
            FROM semester_course
            WHERE course_id = %s AND is_active = 1
            LIMIT 1
        """, (course_id,))
        sc_row = cursor.fetchone()
        semester_id = sc_row['semester_id'] if sc_row else 6

        cursor.execute("""
            UPDATE quizzes
            SET quiz_title = %s,
                time_limit = %s,
                start_time = %s,
                end_time = %s,
                quiz_status = 'Published'
            WHERE id = %s
        """, (quiz_title, time_limit, start_time, end_time, quiz_id))

        cursor.execute("DELETE FROM quiz_semester_course_division WHERE quiz_id = %s", (quiz_id,))
        for div_id in division_ids:
            cursor.execute("""
                INSERT INTO quiz_semester_course_division (quiz_id, semester_id, course_id, division_id)
                VALUES (%s, %s, %s, %s)
            """, (quiz_id, semester_id, course_id, int(div_id)))

        conn.commit()
        return True, "Quiz published successfully."
    except Exception as e:
        conn.rollback()
        print(f"Error publishing quiz: {type(e).__name__}: {e}")
        return False, str(e)
    finally:
        cursor.close()
        conn.close()


def get_professor_results_table(quiz_id):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = """
            SELECT 
                q.id AS quiz_id,
                q.quiz_title,
                s.f_name, s.l_name, s.enrollment_no, s.email,
                qa.attempt_id, qa.total_score, qa.start_time, qa.submit_time, qa.is_published, 
                REPLACE(q.semester, 'Semester ', '') AS sem_no,
                q.course AS course_name
            FROM student_quiz_attempt sqa
            JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id
            JOIN student s ON sqa.student_id = s.id
            JOIN quizzes q ON sqa.quiz_id = q.id
            WHERE sqa.quiz_id = %s
            ORDER BY qa.total_score DESC
        """
        cursor.execute(sql, (quiz_id,))
        return cursor.fetchall() or []
    finally:
        cursor.close()
        conn.close()


def get_dashboard_analytics(teacher_id, course_id=None, division_id=None, quiz_id=None):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        # 1. Fetch Teacher's Active Courses, Divisions, and Quizzes (scoped to active tcd + sc)
        sql_courses = """
            SELECT DISTINCT c.id AS course_id, c.course_name
            FROM course c
            JOIN teacher_course_division tcd ON c.id = tcd.course_id
            JOIN semester_course sc ON c.id = sc.course_id
            WHERE tcd.teacher_id = %s
              AND tcd.is_active = 1
              AND sc.is_active = 1
            ORDER BY c.course_name ASC
        """
        cursor.execute(sql_courses, (teacher_id,))
        available_courses = cursor.fetchall() or []

        for c_item in available_courses:
            cid = c_item['course_id']
            sql_divs = """
                SELECT DISTINCT d.id AS division_id, d.division, sc.semester_id
                FROM division d
                JOIN teacher_course_division tcd ON d.id = tcd.division_id
                JOIN semester_course sc ON tcd.course_id = sc.course_id
                WHERE tcd.teacher_id = %s
                  AND tcd.course_id = %s
                  AND tcd.is_active = 1
                  AND sc.is_active = 1
                ORDER BY d.division ASC
            """
            cursor.execute(sql_divs, (teacher_id, cid))
            raw_divs = cursor.fetchall() or []
            divisions = []
            for d in raw_divs:
                did = d['division_id']
                sem_id = d['semester_id']
                div_letter = d['division']
                dname = f"Division {div_letter}" if not str(div_letter).lower().startswith('division') else str(div_letter)
                sql_quizzes = """
                    SELECT DISTINCT q.id AS quiz_id, q.quiz_title, q.created_at, q.time_limit, q.total_questions
                    FROM quizzes q
                    JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
                    WHERE q.teacher_id = %s
                      AND qscd.course_id = %s
                      AND qscd.division_id = %s
                      AND qscd.semester_id = %s
                    ORDER BY q.id ASC
                """
                cursor.execute(sql_quizzes, (teacher_id, cid, did, sem_id))
                q_list = cursor.fetchall() or []
                divisions.append({
                    "division_id": did,
                    "division_name": dname,
                    "division": div_letter,
                    "semester_id": sem_id,
                    "quizzes": q_list
                })
            c_item['divisions'] = divisions
            c_item['quizzes'] = []

        if course_id and str(course_id).lower() not in ('all', '', 'null', 'undefined'):
            try:
                course_id = int(course_id)
            except (ValueError, TypeError):
                course_id = None
        else:
            course_id = None

        if division_id and str(division_id).lower() not in ('all', '', 'null', 'undefined'):
            try:
                division_id = int(division_id)
            except (ValueError, TypeError):
                division_id = None
        else:
            division_id = None

        if quiz_id and str(quiz_id).lower() not in ('all', '', 'null', 'undefined'):
            try:
                quiz_id = int(quiz_id)
            except (ValueError, TypeError):
                quiz_id = None
        else:
            quiz_id = None

        # --- Compute Overall Unfiltered Totals for Dashboard KPI Cards ---
        cursor.execute("SELECT COUNT(*) AS total FROM quizzes WHERE teacher_id = %s", (teacher_id,))
        overall_quizzes = (cursor.fetchone() or {}).get('total') or 0

        cursor.execute("""
            SELECT COUNT(DISTINCT q_id) AS total FROM (
                SELECT qe.question_id AS q_id
                FROM question_employee qe
                WHERE qe.employee_id = %s
                UNION
                SELECT qc.question_id AS q_id
                FROM question_course qc
                JOIN teacher_course_division tcd ON qc.course_id = tcd.course_id
                WHERE tcd.teacher_id = %s
                  AND tcd.is_active = 1
            ) AS prof_questions
        """, (teacher_id, teacher_id))
        overall_questions = (cursor.fetchone() or {}).get('total') or 0

        cursor.execute("""
            SELECT COUNT(DISTINCT sqa.attempt_id) AS total
            FROM student_quiz_attempt sqa
            JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id
            JOIN quizzes q ON sqa.quiz_id = q.id
            JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
            JOIN student_academic_info sai
              ON sqa.student_id = sai.student_id
             AND sai.semester_id = qscd.semester_id
             AND sai.division_id = qscd.division_id
            WHERE q.teacher_id = %s
              AND sai.is_active = 1
              AND LOWER(qa.attempt_status) IN ('submitted', 'completed')
              AND qa.submit_time IS NOT NULL
        """, (teacher_id,))
        overall_attempts = (cursor.fetchone() or {}).get('total') or 0

        default_distribution = [
            {"bracket": "90% - 100%", "label": "Excellent (9.0 - 10.0)", "count": 0, "color": "#10b981"},
            {"bracket": "75% - 89%", "label": "Good (7.5 - 8.9)", "count": 0, "color": "#3b82f6"},
            {"bracket": "50% - 74%", "label": "Average (5.0 - 7.4)", "count": 0, "color": "#f59e0b"},
            {"bracket": "< 50%", "label": "Needs Support (< 5.0)", "count": 0, "color": "#ef4444"}
        ]

        if not course_id or not division_id:
            return {
                "available_courses": available_courses,
                "selected_course_id": course_id,
                "selected_division_id": division_id,
                "selected_quiz_id": quiz_id,
                "total_quizzes": overall_quizzes,
                "total_questions": overall_questions,
                "turnout_display": f"{overall_attempts} / {overall_quizzes} ({(overall_attempts / overall_quizzes * 100) if overall_quizzes > 0 else 0:.0f}%)",
                "total_attempts": overall_attempts,
                "unique_students": 0,
                "enrolled_students": 0,
                "average_score": 0.0,
                "highest_score": 0.0,
                "lowest_score": 0.0,
                "avg_duration_formatted": "0m 0s",
                "time_limit_minutes": 20,
                "at_risk_count": 0,
                "grade_distribution": default_distribution,
                "distribution_total": 0,
                "toughest_question": None,
                "easiest_question": None,
                "progression": [],
                "students_needing_support": [],
                "recent_activity": []
            }

        # Verify teacher is actively assigned to this course & division and get active semester_id
        cursor.execute("""
            SELECT sc.semester_id
            FROM teacher_course_division tcd
            JOIN semester_course sc ON tcd.course_id = sc.course_id
            WHERE tcd.teacher_id = %s
              AND tcd.course_id = %s
              AND tcd.division_id = %s
              AND tcd.is_active = 1
              AND sc.is_active = 1
            LIMIT 1
        """, (teacher_id, course_id, division_id))
        mapping_row = cursor.fetchone()
        if not mapping_row:
            return {
                "available_courses": available_courses,
                "selected_course_id": course_id,
                "selected_division_id": division_id,
                "selected_quiz_id": quiz_id,
                "total_quizzes": overall_quizzes,
                "total_questions": overall_questions,
                "turnout_display": "0 / 0 (0%)",
                "total_attempts": 0,
                "unique_students": 0,
                "enrolled_students": 0,
                "average_score": 0.0,
                "highest_score": 0.0,
                "lowest_score": 0.0,
                "avg_duration_formatted": "0m 0s",
                "time_limit_minutes": 20,
                "at_risk_count": 0,
                "grade_distribution": default_distribution,
                "distribution_total": 0,
                "toughest_question": None,
                "easiest_question": None,
                "progression": [],
                "students_needing_support": [],
                "recent_activity": []
            }

        active_semester_id = mapping_row['semester_id']

        # 2. Enrolled Students strictly in this active semester & division
        cursor.execute("""
            SELECT COUNT(DISTINCT sai.student_id) AS enrolled
            FROM student_academic_info sai
            WHERE sai.division_id = %s
              AND sai.semester_id = %s
              AND sai.is_active = 1
        """, (division_id, active_semester_id))
        row = cursor.fetchone()
        enrolled_students = row['enrolled'] if row and row['enrolled'] else 0

        # 3. Main Stats Query scoped strictly to active cohort and submitted attempts
        where_clauses = [
            "q.teacher_id = %s",
            "qscd.course_id = %s",
            "qscd.division_id = %s",
            "qscd.semester_id = %s",
            "sai.is_active = 1",
            "LOWER(qa.attempt_status) IN ('submitted', 'completed')",
            "qa.submit_time IS NOT NULL"
        ]
        params = [teacher_id, course_id, division_id, active_semester_id]

        if quiz_id:
            where_clauses.append("sqa.quiz_id = %s")
            params.append(quiz_id)

        where_sql = " AND ".join(where_clauses)

        sql_stats = f"""
            SELECT 
                COUNT(qa.attempt_id) as total_attempts,
                COUNT(DISTINCT sqa.student_id) as unique_students,
                ROUND(AVG(qa.total_score), 2) as average_score,
                MAX(qa.total_score) as highest_score,
                MIN(qa.total_score) as lowest_score,
                ROUND(AVG(TIMESTAMPDIFF(SECOND, qa.start_time, qa.submit_time)), 0) as avg_duration,
                SUM(CASE WHEN qa.total_score >= 9.0 THEN 1 ELSE 0 END) as b_90_100,
                SUM(CASE WHEN qa.total_score >= 7.5 AND qa.total_score < 9.0 THEN 1 ELSE 0 END) as b_75_89,
                SUM(CASE WHEN qa.total_score >= 5.0 AND qa.total_score < 7.5 THEN 1 ELSE 0 END) as b_50_74,
                SUM(CASE WHEN qa.total_score < 5.0 THEN 1 ELSE 0 END) as b_below_50
            FROM quizzes q
            JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
            JOIN student_quiz_attempt sqa ON q.id = sqa.quiz_id
            JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id
            JOIN student_academic_info sai
              ON sqa.student_id = sai.student_id
             AND sai.semester_id = qscd.semester_id
             AND sai.division_id = qscd.division_id
            WHERE {where_sql}
        """
        cursor.execute(sql_stats, tuple(params))
        stats = cursor.fetchone() or {}

        total_attempts = stats.get('total_attempts') or 0
        unique_students = stats.get('unique_students') or 0
        average_score = float(stats.get('average_score') or 0.0)
        highest_score = float(stats.get('highest_score') or 0.0)
        lowest_score = float(stats.get('lowest_score') or 0.0)
        avg_duration_sec = int(stats.get('avg_duration') or 0)

        m, s = divmod(avg_duration_sec, 60)
        avg_duration_formatted = f"{m}m {s}s" if avg_duration_sec > 0 else "0m 0s"

        if enrolled_students > 0:
            turnout_pct = round((unique_students / enrolled_students) * 100, 1)
            turnout_display = f"{unique_students} / {enrolled_students} Students ({turnout_pct}%)"
        elif total_attempts > 0:
            turnout_display = f"{unique_students} Students"
        else:
            turnout_display = "0 / 0 (0%)"

        if not quiz_id:
            cursor.execute(f"""
                SELECT 
                    SUM(CASE WHEN student_avg >= 9.0 THEN 1 ELSE 0 END) AS b_90_100,
                    SUM(CASE WHEN student_avg >= 7.5 AND student_avg < 9.0 THEN 1 ELSE 0 END) AS b_75_89,
                    SUM(CASE WHEN student_avg >= 5.0 AND student_avg < 7.5 THEN 1 ELSE 0 END) AS b_50_74,
                    SUM(CASE WHEN student_avg < 5.0 THEN 1 ELSE 0 END) AS b_below_50,
                    COUNT(*) AS total_students
                FROM (
                    SELECT sqa.student_id, AVG(qa.total_score) AS student_avg
                    FROM quizzes q
                    JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
                    JOIN student_quiz_attempt sqa ON q.id = sqa.quiz_id
                    JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id
                    JOIN student_academic_info sai
                      ON sqa.student_id = sai.student_id
                     AND sai.semester_id = qscd.semester_id
                     AND sai.division_id = qscd.division_id
                    WHERE {where_sql}
                    GROUP BY sqa.student_id
                ) AS student_averages
            """, tuple(params))
            dist_stats = cursor.fetchone() or {}
            b_90_100 = int(dist_stats.get('b_90_100') or 0)
            b_75_89 = int(dist_stats.get('b_75_89') or 0)
            b_50_74 = int(dist_stats.get('b_50_74') or 0)
            b_below_50 = int(dist_stats.get('b_below_50') or 0)
            dist_total = int(dist_stats.get('total_students') or 0)
        else:
            b_90_100 = int(stats.get('b_90_100') or 0)
            b_75_89 = int(stats.get('b_75_89') or 0)
            b_50_74 = int(stats.get('b_50_74') or 0)
            b_below_50 = int(stats.get('b_below_50') or 0)
            dist_total = total_attempts

        grade_distribution = [
            {"bracket": "90% - 100%", "label": "Excellent (9.0 - 10.0)", "count": b_90_100, "color": "#10b981"},
            {"bracket": "75% - 89%", "label": "Good (7.5 - 8.9)", "count": b_75_89, "color": "#3b82f6"},
            {"bracket": "50% - 74%", "label": "Average (5.0 - 7.4)", "count": b_50_74, "color": "#f59e0b"},
            {"bracket": "< 50%", "label": "Needs Support (< 5.0)", "count": b_below_50, "color": "#ef4444"}
        ]

        # 4. Question Difficulty Insights
        sql_questions = f"""
            SELECT 
                qb.id AS question_id,
                qb.question_txt,
                qb.unit,
                COUNT(ar.attempt_id) AS total_responses,
                SUM(CASE WHEN ar.marks_awarded > 0 THEN 1 ELSE 0 END) AS correct_count,
                ROUND((SUM(CASE WHEN ar.marks_awarded > 0 THEN 1 ELSE 0 END) / COUNT(ar.attempt_id)) * 100, 1) AS correct_pct
            FROM attempt_response ar
            JOIN question_bank qb ON ar.question_id = qb.id
            JOIN student_quiz_attempt sqa ON ar.attempt_id = sqa.attempt_id
            JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id
            JOIN quizzes q ON sqa.quiz_id = q.id
            JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
            JOIN student_academic_info sai
              ON sqa.student_id = sai.student_id
             AND sai.semester_id = qscd.semester_id
             AND sai.division_id = qscd.division_id
            WHERE {where_sql}
            GROUP BY qb.id, qb.question_txt, qb.unit
            ORDER BY correct_pct ASC
        """
        cursor.execute(sql_questions, tuple(params))
        question_stats = cursor.fetchall() or []

        toughest_question = None
        easiest_question = None
        if question_stats:
            toughest_question = {
                "question_id": question_stats[0]['question_id'],
                "question_txt": question_stats[0]['question_txt'],
                "unit": question_stats[0]['unit'],
                "correct_pct": float(question_stats[0]['correct_pct']),
                "correct_count": int(question_stats[0]['correct_count']),
                "total_responses": int(question_stats[0]['total_responses'])
            }
            easiest_question = {
                "question_id": question_stats[-1]['question_id'],
                "question_txt": question_stats[-1]['question_txt'],
                "unit": question_stats[-1]['unit'],
                "correct_pct": float(question_stats[-1]['correct_pct']),
                "correct_count": int(question_stats[-1]['correct_count']),
                "total_responses": int(question_stats[-1]['total_responses'])
            }

        # 5. Quiz-over-Quiz Progression
        progression = []
        cursor.execute("""
            SELECT 
                q.id AS quiz_id,
                q.quiz_title,
                COUNT(qa.attempt_id) AS attempt_count,
                ROUND(AVG(qa.total_score), 2) AS average_score,
                MAX(qa.total_score) AS highest_score,
                MIN(qa.total_score) AS lowest_score
            FROM quizzes q
            JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
            LEFT JOIN student_quiz_attempt sqa ON q.id = sqa.quiz_id
            LEFT JOIN student_academic_info sai
              ON sqa.student_id = sai.student_id
             AND sai.semester_id = qscd.semester_id
             AND sai.division_id = qscd.division_id
             AND sai.is_active = 1
            LEFT JOIN quiz_attempt qa
              ON sqa.attempt_id = qa.attempt_id
             AND sai.student_id IS NOT NULL
             AND LOWER(qa.attempt_status) IN ('submitted', 'completed')
             AND qa.submit_time IS NOT NULL
            WHERE q.teacher_id = %s
              AND qscd.course_id = %s
              AND qscd.division_id = %s
              AND qscd.semester_id = %s
            GROUP BY q.id, q.quiz_title, q.created_at
            ORDER BY q.id ASC
        """, (teacher_id, course_id, division_id, active_semester_id))
        p_rows = cursor.fetchall() or []
        for idx, pr in enumerate(p_rows):
            progression.append({
                "quiz_id": pr['quiz_id'],
                "quiz_title": pr['quiz_title'],
                "short_label": f"Q{idx + 1}",
                "average_score": float(pr['average_score'] or 0.0),
                "highest_score": float(pr['highest_score'] or 0.0),
                "lowest_score": float(pr['lowest_score'] or 0.0),
                "attempt_count": int(pr['attempt_count'] or 0)
            })

        # 6. Students Needing Support (< 50%)
        students_needing_support = []
        if not quiz_id:
            sql_support = f"""
                SELECT 
                    s.id AS student_id,
                    COALESCE(s.enrollment_no, CAST(s.id AS CHAR)) AS enrollment_no,
                    COALESCE(TRIM(CONCAT(COALESCE(s.f_name, ''), ' ', COALESCE(s.l_name, ''))), ua.user_name) AS name,
                    ROUND(AVG(qa.total_score), 2) AS avg_score,
                    GROUP_CONCAT(CONCAT('Q', q_num.num, ': ', ROUND(qa.total_score, 1)) ORDER BY q.id SEPARATOR ', ') AS past_scores
                FROM (
                    SELECT sqa.student_id, AVG(qa.total_score) AS student_avg
                    FROM quizzes q
                    JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
                    JOIN student_quiz_attempt sqa ON q.id = sqa.quiz_id
                    JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id
                    JOIN student_academic_info sai
                      ON sqa.student_id = sai.student_id
                     AND sai.semester_id = qscd.semester_id
                     AND sai.division_id = qscd.division_id
                    WHERE {where_sql}
                    GROUP BY sqa.student_id
                    HAVING student_avg < 5.0
                ) AS struggling
                JOIN student s ON struggling.student_id = s.id
                LEFT JOIN user_account ua ON s.id = ua.user_id
                JOIN student_quiz_attempt sqa ON s.id = sqa.student_id
                JOIN quiz_attempt qa
                  ON sqa.attempt_id = qa.attempt_id
                 AND LOWER(qa.attempt_status) IN ('submitted', 'completed')
                 AND qa.submit_time IS NOT NULL
                JOIN quizzes q ON sqa.quiz_id = q.id AND q.teacher_id = %s AND q.course_id = %s
                JOIN quiz_semester_course_division qscd
                  ON q.id = qscd.quiz_id
                 AND qscd.division_id = %s
                 AND qscd.semester_id = %s
                JOIN (
                    SELECT q.id, ROW_NUMBER() OVER (ORDER BY q.id ASC) as num
                    FROM quizzes q
                    JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
                    WHERE q.teacher_id = %s
                      AND qscd.course_id = %s
                      AND qscd.division_id = %s
                      AND qscd.semester_id = %s
                ) q_num ON q.id = q_num.id
                GROUP BY s.id, s.enrollment_no, s.f_name, s.l_name, ua.user_name
                ORDER BY avg_score ASC
            """
            cursor.execute(
                sql_support,
                tuple(params) + (
                    teacher_id, course_id, division_id, active_semester_id,
                    teacher_id, course_id, division_id, active_semester_id
                )
            )
            support_rows = cursor.fetchall() or []
            for sr in support_rows:
                students_needing_support.append({
                    "student_id": sr['student_id'],
                    "enrollment_no": sr['enrollment_no'],
                    "name": sr['name'],
                    "avg_score": float(sr['avg_score'] or 0.0),
                    "past_scores": sr['past_scores'] or "-"
                })
        else:
            sql_support = f"""
                SELECT 
                    qa.attempt_id,
                    sqa.student_id,
                    COALESCE(s.enrollment_no, CAST(sqa.student_id AS CHAR)) AS enrollment_no,
                    COALESCE(TRIM(CONCAT(COALESCE(s.f_name, ''), ' ', COALESCE(s.l_name, ''))), ua.user_name) AS name,
                    q.quiz_title,
                    qa.total_score,
                    COALESCE(TIMESTAMPDIFF(SECOND, qa.start_time, qa.submit_time), 0) AS duration_seconds,
                    qa.submit_time
                FROM quiz_attempt qa
                JOIN student_quiz_attempt sqa ON qa.attempt_id = sqa.attempt_id
                JOIN quizzes q ON sqa.quiz_id = q.id
                JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
                JOIN student_academic_info sai
                  ON sqa.student_id = sai.student_id
                 AND sai.semester_id = qscd.semester_id
                 AND sai.division_id = qscd.division_id
                LEFT JOIN student s ON sqa.student_id = s.id
                LEFT JOIN user_account ua ON sqa.student_id = ua.user_id
                WHERE {where_sql} AND qa.total_score < 5.0
                ORDER BY qa.total_score ASC, qa.submit_time DESC
                LIMIT 50
            """
            cursor.execute(sql_support, tuple(params))
            support_rows = cursor.fetchall() or []
            for sr in support_rows:
                d_sec = int(sr['duration_seconds'] or 0)
                dm, ds = divmod(d_sec, 60)
                sub_time_str = sr['submit_time'].strftime("%b %d, %I:%M %p") if sr['submit_time'] else "-"
                students_needing_support.append({
                    "attempt_id": sr['attempt_id'],
                    "student_id": sr['student_id'],
                    "enrollment_no": sr['enrollment_no'],
                    "name": sr['name'],
                    "quiz_title": sr['quiz_title'],
                    "score": float(sr['total_score'] or 0.0),
                    "duration_formatted": f"{dm}m {ds}s",
                    "submit_time": sub_time_str
                })

        # 7. Recent Submissions Feed (Last 6)
        sql_recent = f"""
            SELECT 
                s.f_name, s.l_name,
                COALESCE(s.enrollment_no, CAST(sqa.student_id AS CHAR)) AS enrollment_no,
                COALESCE(TRIM(CONCAT(COALESCE(s.f_name, ''), ' ', COALESCE(s.l_name, ''))), ua.user_name) AS name,
                q.quiz_title,
                qa.total_score,
                qa.submit_time
            FROM quizzes q
            JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
            JOIN student_quiz_attempt sqa ON q.id = sqa.quiz_id
            JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id
            JOIN student_academic_info sai
              ON sqa.student_id = sai.student_id
             AND sai.semester_id = qscd.semester_id
             AND sai.division_id = qscd.division_id
            LEFT JOIN student s ON sqa.student_id = s.id
            LEFT JOIN user_account ua ON sqa.student_id = ua.user_id
            WHERE {where_sql}
            ORDER BY qa.submit_time DESC
            LIMIT 6
        """
        cursor.execute(sql_recent, tuple(params))
        recent_activity = cursor.fetchall() or []
        for act in recent_activity:
            if act['submit_time']:
                act['submit_time'] = act['submit_time'].strftime("%b %d, %I:%M %p")
            act['total_score'] = float(act['total_score'] or 0.0)

        cursor.execute("""
            SELECT COUNT(DISTINCT q.id) AS total_quizzes
            FROM quizzes q
            JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
            WHERE q.teacher_id = %s
              AND qscd.course_id = %s
              AND qscd.division_id = %s
              AND qscd.semester_id = %s
        """, (teacher_id, course_id, division_id, active_semester_id))
        q_row = cursor.fetchone()
        total_quizzes = q_row['total_quizzes'] if q_row and q_row['total_quizzes'] else len(progression)

        return {
            "available_courses": available_courses,
            "selected_course_id": course_id,
            "selected_division_id": division_id,
            "selected_quiz_id": quiz_id,
            "total_quizzes": total_quizzes,
            "total_questions": overall_questions,
            "turnout_display": turnout_display,
            "total_attempts": total_attempts,
            "unique_students": unique_students,
            "enrolled_students": enrolled_students,
            "average_score": average_score,
            "highest_score": highest_score,
            "lowest_score": lowest_score,
            "avg_duration_formatted": avg_duration_formatted,
            "time_limit_minutes": 20,
            "at_risk_count": len(students_needing_support),
            "grade_distribution": grade_distribution,
            "distribution_total": dist_total,
            "toughest_question": toughest_question,
            "easiest_question": easiest_question,
            "progression": progression,
            "students_needing_support": students_needing_support,
            "recent_activity": recent_activity
        }
    finally:
        cursor.close()
        conn.close()


def get_all_student_marks_for_export(teacher_id, course_id=None, division_id=None, quiz_id=None):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        where_clauses = [
            "q.teacher_id = %s",
            "tcd.is_active = 1",
            "sc.is_active = 1",
            "sai.is_active = 1",
            "LOWER(qa.attempt_status) IN ('submitted', 'completed')",
            "qa.submit_time IS NOT NULL"
        ]
        params = [teacher_id]

        if course_id:
            try:
                where_clauses.append("qscd.course_id = %s")
                params.append(int(course_id))
            except (ValueError, TypeError):
                pass

        if division_id and str(division_id).lower() not in ('all', '', 'null', 'undefined'):
            try:
                where_clauses.append("qscd.division_id = %s")
                params.append(int(division_id))
            except (ValueError, TypeError):
                pass

        if quiz_id and str(quiz_id).lower() not in ('all', '', 'null', 'undefined'):
            try:
                where_clauses.append("sqa.quiz_id = %s")
                params.append(int(quiz_id))
            except (ValueError, TypeError):
                pass

        where_sql = " AND ".join(where_clauses)

        sql = f"""
            SELECT 
                q.quiz_title, 
                COALESCE(c.course_name, q.course, 'N/A') AS course,
                COALESCE(s.enrollment_no, CAST(sqa.student_id AS CHAR)) AS enrollment_no,
                COALESCE(s.f_name, '') AS f_name, 
                COALESCE(s.l_name, '') AS l_name, 
                COALESCE(TRIM(CONCAT(COALESCE(s.f_name, ''), ' ', COALESCE(s.l_name, ''))), ua.user_name) AS student_name,
                qa.total_score, 
                qa.submit_time
            FROM quizzes q
            JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
            JOIN teacher_course_division tcd
              ON tcd.teacher_id = q.teacher_id
             AND tcd.course_id = qscd.course_id
             AND tcd.division_id = qscd.division_id
            JOIN semester_course sc
              ON sc.course_id = tcd.course_id
             AND sc.semester_id = qscd.semester_id
            JOIN student_quiz_attempt sqa ON q.id = sqa.quiz_id
            JOIN student_academic_info sai
              ON sai.student_id = sqa.student_id
             AND sai.semester_id = sc.semester_id
             AND sai.division_id = tcd.division_id
            JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id
            LEFT JOIN student s ON sqa.student_id = s.id
            LEFT JOIN user_account ua ON sqa.student_id = ua.user_id
            LEFT JOIN course c ON q.course_id = c.id
            WHERE {where_sql}
            ORDER BY q.id ASC, qa.total_score DESC
        """
        cursor.execute(sql, tuple(params))
        rows = cursor.fetchall() or []
        for r in rows:
            if r.get('total_score') is not None:
                r['total_score'] = float(r['total_score'])
        return rows
    finally:
        cursor.close()
        conn.close()


def get_quiz_for_student(token):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        cursor.execute("""
            SELECT quiz_title, start_time, end_time
            FROM quizzes
            WHERE quiz_token = %s
        """, (token,))
        quiz_meta = cursor.fetchone()

        if not quiz_meta:
            return {'error': 'Quiz not found.'}

        now = datetime.now()
        if quiz_meta['start_time'] and now < quiz_meta['start_time']:
            return {'error': f"Quiz is scheduled to start at {quiz_meta['start_time']}."}
        if quiz_meta['end_time'] and now > quiz_meta['end_time']:
            return {'error': "This quiz schedule has expired."}

        cursor.execute("""
            SELECT q.quiz_title, qb.id as question_id, qb.question_txt,
                   am.id as option_id, am.option_text
            FROM quizzes q
            JOIN quiz_questions_generated qqg ON q.id = qqg.quiz_id
            JOIN question_bank qb ON qqg.question_id = qb.id
            JOIN answer_map am ON qb.id = am.question_id
            WHERE q.quiz_token = %s
        """, (token,))
        quiz_info = cursor.fetchall() or []

        if not quiz_info:
            return {'error': 'No questions found for this quiz.'}

        quiz_data = {
            "title": quiz_info[0]['quiz_title'],
            "questions": {}
        }
        for row in quiz_info:
            q_id = row['question_id']
            if q_id not in quiz_data['questions']:
                quiz_data['questions'][q_id] = {
                    "id": q_id,
                    "text": row['question_txt'],
                    "options": []
                }
            quiz_data['questions'][q_id]['options'].append({
                "id": row['option_id'],
                "text": row['option_text']
            })

        quiz_data['questions'] = list(quiz_data['questions'].values())
        return quiz_data
    finally:
        cursor.close()
        conn.close()


def delete_quiz_attempt(attempt_id):
    conn = get_db_connection()
    cursor = conn.cursor()
    try:
        cursor.execute("DELETE FROM attempt_response WHERE attempt_id = %s", (attempt_id,))
        cursor.execute("DELETE FROM student_quiz_attempt WHERE attempt_id = %s", (attempt_id,))
        cursor.execute("DELETE FROM quiz_attempt WHERE attempt_id = %s", (attempt_id,))
        conn.commit()
        return True
    except Exception as e:
        conn.rollback()
        print(f"Error deleting attempt: {e}")
        return False
    finally:
        cursor.close()
        conn.close()


def get_pending_students(quiz_id):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = """
            SELECT s.f_name, s.l_name, s.enrollment_no, s.email
            FROM student s
            JOIN student_academic_info sai ON s.id = sai.student_id
            JOIN quizzes q ON q.id = %s
            JOIN quiz_semester_course_division qscd
              ON q.id = qscd.quiz_id
             AND sai.semester_id = qscd.semester_id
             AND sai.division_id = qscd.division_id
            LEFT JOIN student_quiz_attempt sqa ON s.id = sqa.student_id AND sqa.quiz_id = q.id
            WHERE sai.is_active = 1
              AND sqa.attempt_id IS NULL
            ORDER BY s.enrollment_no ASC
        """
        cursor.execute(sql, (quiz_id,))
        return cursor.fetchall() or []
    finally:
        cursor.close()
        conn.close()


def get_professor_course_roster(teacher_id, course_id, division_id=None):
    """Fetches only active students enrolled in the teacher's active semester & division for this course."""
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        where_div_clause = "AND tcd.division_id = %s" if division_id else ""
        sql = f"""
            SELECT 
                s.id as student_id,
                COALESCE(s.enrollment_no, CAST(s.id AS CHAR)) as enrollment_no,
                COALESCE(TRIM(CONCAT(COALESCE(s.f_name, ''), ' ', COALESCE(s.l_name, ''))), ua.user_name) as student_name,
                s.email,
                COUNT(DISTINCT qa.attempt_id) as quizzes_attempted,
                (
                    SELECT COUNT(DISTINCT q.id)
                    FROM quizzes q
                    JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
                    WHERE qscd.course_id = tcd.course_id
                      AND qscd.division_id = tcd.division_id
                      AND qscd.semester_id = sc.semester_id
                      AND q.teacher_id = tcd.teacher_id
                ) as total_quizzes,
                ROUND(AVG(qa.total_score), 2) as avg_score
            FROM teacher_course_division tcd
            JOIN semester_course sc
              ON tcd.course_id = sc.course_id
             AND sc.is_active = 1
            JOIN student_academic_info sai
              ON sai.division_id = tcd.division_id
             AND sai.semester_id = sc.semester_id
             AND sai.is_active = 1
            JOIN student s ON s.id = sai.student_id
            LEFT JOIN user_account ua ON s.id = ua.user_id
            LEFT JOIN (
                SELECT sqa.student_id, qscd.course_id, qscd.division_id, qscd.semester_id, q.teacher_id, qa.attempt_id, qa.total_score
                FROM student_quiz_attempt sqa
                JOIN quiz_attempt qa
                  ON sqa.attempt_id = qa.attempt_id
                 AND LOWER(qa.attempt_status) IN ('submitted', 'completed')
                 AND qa.submit_time IS NOT NULL
                JOIN quizzes q ON sqa.quiz_id = q.id
                JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
            ) qa
              ON qa.student_id = s.id
             AND qa.course_id = tcd.course_id
             AND qa.division_id = tcd.division_id
             AND qa.semester_id = sc.semester_id
             AND qa.teacher_id = tcd.teacher_id
            WHERE tcd.teacher_id = %s
              AND tcd.course_id = %s
              AND tcd.is_active = 1
              {where_div_clause}
            GROUP BY s.id, s.enrollment_no, student_name, s.email, tcd.course_id, tcd.division_id, sc.semester_id, tcd.teacher_id
            ORDER BY s.enrollment_no ASC
        """
        params = (teacher_id, course_id, division_id) if division_id else (teacher_id, course_id)
        cursor.execute(sql, params)
        rows = cursor.fetchall() or []
        roster = []
        for r in rows:
            quizzes_attempted = int(r.get('quizzes_attempted') or 0)
            total_quizzes = int(r.get('total_quizzes') or 0)
            avg_score = float(r['avg_score']) if r.get('avg_score') is not None else None

            if quizzes_attempted == 0:
                status = "Not Attempted"
            elif avg_score is not None and avg_score >= 7.5:
                status = "Good"
            elif avg_score is not None and avg_score >= 5.0:
                status = "Average"
            else:
                status = "Needs Support"

            roster.append({
                "student_id": r['student_id'],
                "enrollment_no": r['enrollment_no'],
                "student_name": r['student_name'],
                "email": r.get('email') or '',
                "quizzes_attempted": quizzes_attempted,
                "total_quizzes": total_quizzes,
                "quizzes_attempted_display": f"{quizzes_attempted} / {total_quizzes}",
                "avg_score": avg_score,
                "status": status
            })
        return roster
    except Exception as e:
        print(f"Error fetching course roster: {e}")
        return []
    finally:
        cursor.close()
        conn.close()


def get_student_course_history(student_id, *args, **kwargs):
    """
    Supports both signatures:
      - get_student_course_history(student_id, course_id)
      - get_student_course_history(student_id, teacher_id, course_id)
    """
    teacher_id = kwargs.get('teacher_id')
    course_id = kwargs.get('course_id')
    if len(args) == 1 and course_id is None:
        course_id = args[0]
    elif len(args) >= 2:
        teacher_id = args[0] if teacher_id is None else teacher_id
        course_id = args[1] if course_id is None else course_id

    if course_id is None:
        return []

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        teacher_filter = "AND gq.teacher_id = %s" if teacher_id is not None else ""
        sql = f"""
            SELECT 
                qa.attempt_id,
                gq.quiz_title,
                COALESCE(gq.total_questions, 10) AS total_marks,
                qa.total_score,
                qa.attempt_status,
                qa.submit_time
            FROM student_quiz_attempt sqa
            JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id
            JOIN quizzes gq ON sqa.quiz_id = gq.id
            JOIN quiz_semester_course_division qscd ON gq.id = qscd.quiz_id
            JOIN semester_course sc
              ON qscd.course_id = sc.course_id
             AND qscd.semester_id = sc.semester_id
             AND sc.is_active = 1
            WHERE sqa.student_id = %s
              AND qscd.course_id = %s
              {teacher_filter}
            ORDER BY qa.submit_time DESC
        """
        params = (student_id, course_id, teacher_id) if teacher_id is not None else (student_id, course_id)
        cursor.execute(sql, params)
        return cursor.fetchall() or []
    except Exception as e:
        print(f"Error fetching student history: {e}")
        return []
    finally:
        cursor.close()
        conn.close()


def get_student_attempt_details(attempt_id):
    """Fetches detailed summary, per-question option breakdown, and topic/unit weak-area insights."""
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql_meta = """
            SELECT 
                qa.attempt_id,
                qa.start_time,
                qa.submit_time,
                qa.total_score,
                qa.attempt_status,
                qa.is_published,
                qa.is_submitted,
                sqa.student_id,
                sqa.quiz_id,
                q.quiz_title,
                q.course,
                q.course_id,
                q.total_questions,
                COALESCE(q.total_questions, 10) AS total_marks,
                COALESCE(s.enrollment_no, CAST(sqa.student_id AS CHAR)) AS enrollment_no,
                COALESCE(TRIM(CONCAT(COALESCE(s.f_name, ''), ' ', COALESCE(s.l_name, ''))), ua.user_name) AS student_name
            FROM quiz_attempt qa
            JOIN student_quiz_attempt sqa ON qa.attempt_id = sqa.attempt_id
            JOIN quizzes q ON sqa.quiz_id = q.id
            LEFT JOIN student s ON sqa.student_id = s.id
            LEFT JOIN user_account ua ON sqa.student_id = ua.user_id
            WHERE qa.attempt_id = %s
            LIMIT 1
        """
        cursor.execute(sql_meta, (attempt_id,))
        meta = cursor.fetchone()

        if not meta:
            return None

        course_id = meta.get('course_id')
        if meta.get('start_time'):
            meta['start_time'] = meta['start_time'].isoformat()
        if meta.get('submit_time'):
            meta['submit_time'] = meta['submit_time'].isoformat()
        meta['total_score'] = float(meta['total_score']) if meta.get('total_score') is not None else 0.0

        unit_lookup = {}
        if course_id is not None:
            try:
                cursor.execute("""
                    SELECT unit_number, unit_title, unit_topics
                    FROM course_syllabus_units
                    WHERE course_id = %s
                """, (course_id,))
                for u_row in (cursor.fetchall() or []):
                    unit_lookup[str(u_row['unit_number'])] = {
                        "unit_title": u_row.get('unit_title'),
                        "unit_topics": u_row.get('unit_topics')
                    }
            except Exception:
                unit_lookup = {}

        sql_questions = """
            SELECT 
                ar.question_id,
                ar.selected_option_id,
                ar.marks_awarded,
                qb.question_txt,
                qb.question_type,
                qb.unit,
                COALESCE(qb.marks, 1) AS marks,
                am.id AS option_id,
                am.option_text,
                am.is_correct
            FROM attempt_response ar
            JOIN question_bank qb ON ar.question_id = qb.id
            LEFT JOIN answer_map am ON qb.id = am.question_id
            WHERE ar.attempt_id = %s
            ORDER BY ar.question_id ASC, am.id ASC
        """
        cursor.execute(sql_questions, (attempt_id,))
        rows = cursor.fetchall() or []

        questions_map = {}
        for r in rows:
            qid = r['question_id']
            if qid not in questions_map:
                unit_key = str(r['unit']) if r.get('unit') is not None else "General"
                unit_meta = unit_lookup.get(unit_key, {})
                questions_map[qid] = {
                    "question_id": qid,
                    "question_txt": r['question_txt'],
                    "question_type": r.get('question_type'),
                    "unit": r['unit'],
                    "unit_title": unit_meta.get('unit_title') or f"Unit {unit_key}",
                    "unit_topics": unit_meta.get('unit_topics') or "",
                    "marks": int(r['marks'] or 1),
                    "marks_awarded": float(r['marks_awarded']) if r.get('marks_awarded') is not None else 0.0,
                    "selected_option_id": r['selected_option_id'],
                    "options": []
                }

            if r.get('option_id') is not None:
                is_selected = (r['selected_option_id'] is not None and str(r['option_id']) == str(r['selected_option_id']))
                is_correct = r.get('is_correct') in (1, '1', True, b'\x01')

                if is_selected and is_correct:
                    status = "correct"
                elif is_selected and not is_correct:
                    status = "wrong"
                elif not is_selected and is_correct:
                    status = "missed"
                else:
                    status = "neutral"

                questions_map[qid]["options"].append({
                    "id": r['option_id'],
                    "text": r['option_text'],
                    "is_correct": bool(is_correct),
                    "status": status
                })

        questions_list = list(questions_map.values())
        weak_area_buckets = {}

        for q in questions_list:
            unit_key = str(q['unit']) if q.get('unit') is not None else "General"
            unit_meta = unit_lookup.get(unit_key, {})
            topic_label = (
                f"Unit {unit_key} - {unit_meta['unit_title']}"
                if unit_meta.get('unit_title')
                else f"Unit {unit_key}"
            )
            max_marks = float(q.get('marks') or 0)
            earned_marks = float(q.get('marks_awarded') or 0)

            if topic_label not in weak_area_buckets:
                weak_area_buckets[topic_label] = {
                    "topic": topic_label,
                    "unit": q.get('unit'),
                    "topics_covered": unit_meta.get('unit_topics') or "",
                    "earned_marks": 0.0,
                    "total_marks": 0.0,
                    "questions_count": 0,
                    "weak_questions_count": 0
                }

            bucket = weak_area_buckets[topic_label]
            bucket["earned_marks"] += earned_marks
            bucket["total_marks"] += max_marks
            bucket["questions_count"] += 1
            if earned_marks < max_marks:
                bucket["weak_questions_count"] += 1

        weak_areas = []
        for bucket in weak_area_buckets.values():
            total_m = bucket["total_marks"]
            earned_m = bucket["earned_marks"]
            accuracy = round((earned_m / total_m) * 100, 1) if total_m > 0 else 0.0
            if accuracy < 70.0 or bucket["weak_questions_count"] > 0:
                weak_areas.append({
                    "topic": bucket["topic"],
                    "unit": bucket["unit"],
                    "topics_covered": bucket["topics_covered"],
                    "earned_marks": round(earned_m, 2),
                    "total_marks": round(total_m, 2),
                    "accuracy": accuracy,
                    "questions_count": bucket["questions_count"],
                    "weak_questions_count": bucket["weak_questions_count"]
                })

        weak_areas.sort(key=lambda x: x["accuracy"])

        return {
            "meta": meta,
            "questions": questions_list,
            "weak_areas": weak_areas
        }
    except Exception as e:
        print(f"Error fetching student attempt details: {e}")
        return None
    finally:
        cursor.close()
        conn.close()


def update_attempt_grade(attempt_id, new_score):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        # 1. Fetch quiz metadata & score
        sql_meta = """
            SELECT 
                qa.attempt_id,
                qa.start_time,
                qa.submit_time,
                qa.total_score,
                qa.attempt_status,
                qa.is_published,
                qa.is_submitted,
                sqa.student_id,
                sqa.quiz_id,
                q.quiz_title,
                q.course,
                COALESCE(q.total_questions, 10) AS total_marks,
                COALESCE(s.enrollment_no, CAST(sqa.student_id AS CHAR)) AS enrollment_no,
                COALESCE(TRIM(CONCAT(COALESCE(s.f_name, ''), ' ', COALESCE(s.l_name, ''))), ua.user_name) AS student_name
            FROM quiz_attempt qa
            JOIN student_quiz_attempt sqa ON qa.attempt_id = sqa.attempt_id
            JOIN quizzes q ON sqa.quiz_id = q.id
            LEFT JOIN student s ON sqa.student_id = s.id
            LEFT JOIN user_account ua ON sqa.student_id = ua.user_id
            WHERE qa.attempt_id = %s
            LIMIT 1
        """
        cursor.execute(sql_meta, (attempt_id,))
        meta = cursor.fetchone()

        if not meta:
            return None

        if meta.get('start_time'):
            meta['start_time'] = meta['start_time'].isoformat()
        if meta.get('submit_time'):
            meta['submit_time'] = meta['submit_time'].isoformat()
        meta['total_score'] = float(meta['total_score']) if meta.get('total_score') is not None else 0.0

        # 2. Fetch all questions & options for this attempt from attempt_response + answer_map
        sql_questions = """
            SELECT 
                ar.question_id,
                ar.selected_option_id,
                ar.marks_awarded,
                qb.question_txt,
                qb.unit,
                COALESCE(qb.marks, 1) AS marks,
                am.id AS option_id,
                am.option_text,
                am.is_correct
            FROM attempt_response ar
            JOIN question_bank qb ON ar.question_id = qb.id
            LEFT JOIN answer_map am ON qb.id = am.question_id
            WHERE ar.attempt_id = %s
            ORDER BY ar.question_id ASC, am.id ASC
        """
        cursor.execute(sql_questions, (attempt_id,))
        rows = cursor.fetchall() or []

        questions_map = {}
        for r in rows:
            qid = r['question_id']
            if qid not in questions_map:
                questions_map[qid] = {
                    "question_id": qid,
                    "question_txt": r['question_txt'],
                    "unit": r['unit'],
                    "marks": int(r['marks'] or 1),
                    "marks_awarded": float(r['marks_awarded']) if r.get('marks_awarded') is not None else 0.0,
                    "selected_option_id": r['selected_option_id'],
                    "options": []
                }

            if r.get('option_id') is not None:
                is_selected = str(r['option_id']) == str(r['selected_option_id'])
                is_correct = r.get('is_correct') == 1

                if is_selected and is_correct:
                    status = "correct"
                elif is_selected and not is_correct:
                    status = "wrong"
                elif not is_selected and is_correct:
                    status = "missed"
                else:
                    status = ""

                questions_map[qid]["options"].append({
                    "id": r['option_id'],
                    "text": r['option_text'],
                    "is_correct": bool(is_correct),
                    "status": status
                })

        return {
            "meta": meta,
            "questions": list(questions_map.values())
        }
    except Exception as e:
        print(f"Error fetching student attempt details: {e}")
        return None
    finally:
        cursor.close()
        conn.close()


# Backward-compatible alias for any routes calling update_manual_grade
update_manual_grade = update_attempt_grade
