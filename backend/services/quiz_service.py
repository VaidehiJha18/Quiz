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
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        cursor.execute("SELECT id FROM quizzes WHERE quiz_token = %s", (token,))
        quiz = cursor.fetchone()
        if not quiz:
            raise ValueError("Quiz not found for token")

        quiz_id = quiz['id']
        score = 0

        if isinstance(answers, dict):
            for q_id, selected_opt in answers.items():
                try:
                    qid_int = int(q_id)
                except (ValueError, TypeError):
                    continue

                cursor.execute(
                    "SELECT id, option_text, is_correct, marks FROM question_bank qb LEFT JOIN answer_map am ON qb.id = am.question_id WHERE qb.id = %s",
                    (qid_int,)
                )
                rows = cursor.fetchall()
                for r in rows:
                    is_match = (
                        str(r.get('id')) == str(selected_opt)
                        or str(r.get('option_text')) == str(selected_opt)
                    )
                    if is_match and r.get('is_correct') == 1:
                        score += int(r.get('marks') or 1)
                        break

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
        else:
            cursor.execute(
                """
                INSERT INTO quiz_attempt (start_time, submit_time, total_score, is_published, attempt_status, is_submitted, student_id, quiz_id)
                VALUES (NOW(), NOW(), %s, 0, 'Submitted', 1, %s, %s)
                """,
                (score, student_id, quiz_id)
            )
            attempt_id = cursor.lastrowid
            cursor.execute(
                "INSERT INTO student_quiz_attempt (student_id, quiz_id, attempt_id) VALUES (%s, %s, %s)",
                (student_id, quiz_id, attempt_id)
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


# 13. Get Divisions for Publish
def get_divisions_for_publish(teacher_id, course_id):
    """Fetches divisions assigned to this professor for a specific course."""
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = """
            SELECT DISTINCT d.id, d.division
            FROM division d
            JOIN teacher_course_division tcd ON d.id = tcd.division_id
            WHERE tcd.teacher_id = %s AND tcd.course_id = %s
            ORDER BY d.division ASC
        """
        cursor.execute(sql, (teacher_id, course_id))
        return cursor.fetchall() or []
    except Exception as e:
        print(f"Error fetching divisions for publish: {e}")
        return []
    finally:
        cursor.close()
        conn.close()