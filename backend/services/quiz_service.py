from ..extensions import get_db_connection
from ..import create_app
import random
import pymysql
from flask import session
from datetime import datetime, timedelta
import uuid
import random
from wtforms import StringField, SelectField, SubmitField
from wtforms.validators import DataRequired 
import os
from . import semantic_service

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
        # 🔍 PRINT 2: Check if MySQL returned rows or an empty list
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

# 2. Add a New Question           ❤️❤️❤️❤️❤️ 
def insert_question(form_data, teacher_id): 
    conn = get_db_connection()
    cursor = conn.cursor()

    DEFAULT_TYPE = "MCQ"
    unit_value = int(form_data.get('unit', 1)) # ✅ Grabs the unit from frontend ❤️❤️❤️
    DEFAULT_MARKS = int(form_data.get('marks', 1))

    course_id = form_data.get('course_id')
    if not course_id:
        raise ValueError("Course ID is required to add a question.")

    try:
        # Insert into Question Bank
        sql_insert_question = """
            INSERT INTO question_bank (question_txt, question_type, unit, marks)
            VALUES (%s, %s, %s, %s)
        """
        cursor.execute(sql_insert_question, (
            form_data['text'], 
            DEFAULT_TYPE,  
            unit_value,  # ✅ Pass the dynamic unit here
            DEFAULT_MARKS,
        ))
        new_question_id = cursor.lastrowid

        # Insert Options
        sql_insert_options = """
            INSERT INTO answer_map (question_id, option_text, is_correct)
            VALUES (%s, %s, %s)
        """
        
        # Handle options (flexible for list of dicts or list of strings)
        if 'options' in form_data and isinstance(form_data['options'][0], dict):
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

        # Link Question to Teacher
        sql_link_creator = "INSERT INTO question_employee (question_id, employee_id) VALUES (%s, %s)"
        cursor.execute(sql_link_creator, (new_question_id, teacher_id))

        # Link Question to Course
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
    print(questions_with_options)
    return questions_with_options

# 4. Update Question
def update_question(question_id, data):
    """Updates the question text and re-saves all options/answers in a transaction.
    Also updates the question->course mapping if 'course_id' is provided in the payload."""
    conn = get_db_connection()
    cursor = conn.cursor()
    
    # 1. Update the question text in question_bank
    sql_update_question = """
        UPDATE question_bank SET question_txt = %s, unit = %s WHERE id = %s
    """
    
    # 2. Delete existing answers/options from answer_map
    sql_delete_options = """
        DELETE FROM answer_map WHERE question_id = %s
    """
    
    # 3. Insert the new/updated options into answer_map
    sql_insert_options = """
        INSERT INTO answer_map (question_id, option_text, is_correct)
        VALUES (%s, %s, %s)
    """

    # 4. SQL for updating course mapping
    sql_delete_qc = """
        DELETE FROM question_course WHERE question_id = %s
    """
    sql_insert_qc = """
        INSERT INTO question_course (question_id, course_id) VALUES (%s, %s)
    """

    try:
        # Start Transaction
        conn.begin()
        
        # --- Update Question Bank ---
        unit_value = int(data.get('unit', 1))
        cursor.execute(sql_update_question, (data['text'], unit_value, question_id))

        # --- Delete Old Options ---
        cursor.execute(sql_delete_options, (question_id,))

        # --- Insert New Options ---
        correct_index = int(data.get('correct_index', -1))
        
        # Note: We use data['options'] which includes the empty strings for up to 4 options
        for index, option_text in enumerate(data['options']):
            # Skip inserting empty options if they were not provided
            if not option_text.strip():
                continue
                
            is_correct_flag = 1 if index == correct_index else 0
            
            cursor.execute(sql_insert_options, (
                question_id,
                option_text,
                is_correct_flag,
            ))

        # --- Update course mapping if provided ---
        if 'course_id' in data and data['course_id']:
            cursor.execute(sql_delete_qc, (question_id,))
            cursor.execute(sql_insert_qc, (question_id, data['course_id']))
            
        # Commit all changes if successful
        conn.commit()
        return True
        
    except Exception as e:
        conn.rollback() # Revert all changes if any step failed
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

# 8. Generate and Save Quiz ❤️❤️❤️❤️❤️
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

        # 2. Fetch randomized candidate pool (Teacher-specific first)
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

        # Fallback: Course-wide pool if no teacher-specific questions exist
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

        # 3. Semantic Question Deduplication (Transformer Pipeline)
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

        # Assign Metadata Variables
        school_name = meta['school_name'] if meta else "N/A"
        dept_name = meta['dept_name'] if meta else "N/A"
        prog_name = meta['program_name'] if meta else "N/A"
        sem_name = f"Semester {meta['semester_id']}" if meta else "N/A"
        course_name = meta['course_name'] if meta else "N/A"
        print(f"DEBUG: Generating quiz for Course: {course_name} | Selected: {len(selected_questions)} | Semantic Duplicates Skipped: {skipped_count}")

        count = len(selected_questions)

        # Generate Quiz Token and Access Link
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

# 9. Generate Quiz  ❤️❤️❤️❤️❤️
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

# 10. Get Quiz Preview ❤️❤️❤️❤️❤️
def get_quiz_preview_details(token):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        # 1. Get the Quiz ID from the Token
        cursor.execute("SELECT id, quiz_title FROM quizzes WHERE quiz_token = %s", (token,))
        quiz = cursor.fetchone()
        
        if not quiz:
            print(f"DEBUG: Quiz not found for token: {token}")
            return None
        
        # 2. Fetch Questions using the Quiz ID (NOT the token)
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
        # ⚠️ FIX: Pass quiz['id'], not token
        cursor.execute(sql, (quiz['id'],)) 
        results = cursor.fetchall()        
        if not results:
            return {"title": quiz['quiz_title'], "questions": []}
        # 3. Restructure Data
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

# 11. Delete Quiz ❤️❤️❤️❤️❤️
def delete_quiz(quiz_id):
    conn = get_db_connection()
    cursor = conn.cursor()
    try:
        # 1. Delete linked questions in the generated quiz table
        cursor.execute("DELETE FROM quiz_questions_generated WHERE quiz_id = %s", (quiz_id,))
        
        # 2. Delete the quiz entry itself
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
        # SQL to join the question with all its options and correct flag and course mapping
        sql = """
            SELECT 
                qb.id AS question_id,
                qb.question_txt, 
                qb.unit,      # ❤️❤️❤️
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
            return None # Question not found
        question_data = {
            'text': results[0]['question_txt'],
            'unit': results[0]['unit'], # ❤️❤️❤️
            'options': [],
            'correct': '', # Will hold the index (0, 1, 2, 3) as a string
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
        # Find the index of the correct text and store it as a string
        if correct_text in option_texts:
            correct_index = option_texts.index(correct_text)
            question_data['correct'] = str(correct_index)
        else:
             question_data['correct'] = '' # Failsafe
        
        return question_data

    except Exception as e:
        print(f"Database error in get_question_by_id: {e}")
        return None
    finally:
        cursor.close()
        conn.close()    

#  Publishing Part ❤️❤️❤️❤️❤️

# Add this new function to fetch divisions allowed for this teacher
def get_divisions_for_publish(teacher_id, course_id):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        # Fetch only divisions where the teacher is assigned to this course
        sql = """
            SELECT d.id, d.division 
            FROM division d
            JOIN teacher_course_division tcd ON d.id = tcd.division_id
            WHERE tcd.teacher_id = %s AND tcd.course_id = %s
            ORDER BY d.division ASC
        """
        cursor.execute(sql, (teacher_id, course_id))
        return cursor.fetchall()
    except Exception as e:
        print(f"Error fetching divisions: {e}")
        return []
    finally:
        cursor.close()
        conn.close()

def check_division_schedule_conflict(division_ids, start_time, end_time, current_quiz_id=None):
    """
    Checks if any of the given division_ids already have an active/published quiz
    scheduled in an overlapping time window.
    
    Two time slots overlap when:
      (Existing Start < New End) AND (Existing End > New Start)
    
    Returns (True, conflicting_division_name) if a conflict exists, otherwise (False, None).
    """
    if not start_time or not end_time or not division_ids:
        return False, None

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        format_strings = ', '.join(['%s'] * len(division_ids))
        
        # SQL query to detect overlapping time slots for the given divisions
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

        # Exclude self when updating/re-publishing an existing quiz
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
    """Updates quiz status, scheduling times, and links it to specific divisions after checking for conflicts."""
    
    # 1. Check for schedule conflicts across selected divisions
    has_conflict, conflicting_div = check_division_schedule_conflict(
        division_ids=division_ids,
        start_time=start_time,
        end_time=end_time,
        current_quiz_id=quiz_id
    )

    if has_conflict:
        return False, f"Division {conflicting_div} already has a scheduled quiz during this time slot."

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        # 2. Update Quiz Metadata including start_time and end_time
        update_quiz_sql = """
            UPDATE quizzes 
            SET time_limit = %s, quiz_status = 'Published', quiz_title = %s,
                start_time = %s, end_time = %s
            WHERE id = %s
        """
        cursor.execute(update_quiz_sql, (time_limit, quiz_title, start_time, end_time, quiz_id))

        # 3. Get Course and Semester info from the quiz
        get_ids_sql = """
            SELECT q.course_id, sc.semester_id 
            FROM quizzes q
            JOIN semester_course sc ON q.course_id = sc.course_id
            WHERE q.id = %s LIMIT 1
        """
        cursor.execute(get_ids_sql, (quiz_id,))
        meta = cursor.fetchone()
        
        if not meta:
            raise Exception("Could not verify course/semester details.")
            
        course_id = meta['course_id']
        semester_id = meta['semester_id']

        # 4. Link Quiz to Selected Divisions
        cursor.execute("DELETE FROM quiz_semester_course_division WHERE quiz_id = %s", (quiz_id,))

        insert_div_sql = """
            INSERT INTO quiz_semester_course_division 
            (quiz_id, semester_id, course_id, division_id)
            VALUES (%s, %s, %s, %s)
        """
        
        for div_id in division_ids:
            cursor.execute(insert_div_sql, (quiz_id, semester_id, course_id, div_id))

        conn.commit()
        return True, "Quiz scheduled & published successfully!"
    except Exception as e:
        conn.rollback()
        print(f"Error publishing quiz: {type(e).__name__}: {e}")
        return False, "Failed to publish quiz due to internal error."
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
        return cursor.fetchall()
    finally:
        cursor.close()
        conn.close()


# --- ANALYTICS DASHBOARD ---

def get_dashboard_analytics(teacher_id, course_id=None, division_id=None, quiz_id=None):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        # 1. Fetch Teacher's Courses and their Divisions & Quizzes for dropdown filters
        sql_courses = """
            SELECT DISTINCT c.id AS course_id, c.course_name
            FROM course c
            JOIN teacher_course_division tcd ON c.id = tcd.course_id
            WHERE tcd.teacher_id = %s
            UNION
            SELECT DISTINCT c.id AS course_id, c.course_name
            FROM course c
            JOIN quizzes q ON c.id = q.course_id
            WHERE q.teacher_id = %s
            ORDER BY course_name ASC
        """
        cursor.execute(sql_courses, (teacher_id, teacher_id))
        available_courses = cursor.fetchall() or []

        for c_item in available_courses:
            cid = c_item['course_id']
            sql_divs = """
                SELECT DISTINCT d.id AS division_id, d.division
                FROM division d
                JOIN teacher_course_division tcd ON d.id = tcd.division_id
                WHERE tcd.teacher_id = %s AND tcd.course_id = %s
                UNION
                SELECT DISTINCT d.id AS division_id, d.division
                FROM division d
                JOIN quiz_semester_course_division qscd ON d.id = qscd.division_id
                JOIN quizzes q ON qscd.quiz_id = q.id
                WHERE q.teacher_id = %s AND qscd.course_id = %s
                ORDER BY division ASC
            """
            cursor.execute(sql_divs, (teacher_id, cid, teacher_id, cid))
            raw_divs = cursor.fetchall() or []
            divisions = []
            for d in raw_divs:
                did = d['division_id']
                div_letter = d['division']
                dname = f"Division {div_letter}" if not str(div_letter).lower().startswith('division') else str(div_letter)
                sql_quizzes = """
                    SELECT DISTINCT q.id AS quiz_id, q.quiz_title, q.created_at, q.duration AS time_limit, q.total_questions
                    FROM quizzes q
                    JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
                    WHERE q.teacher_id = %s AND qscd.course_id = %s AND qscd.division_id = %s
                    ORDER BY q.id ASC
                """
                cursor.execute(sql_quizzes, (teacher_id, cid, did))
                q_list = cursor.fetchall() or []
                divisions.append({
                    "division_id": did,
                    "division_name": dname,
                    "division": div_letter,
                    "quizzes": q_list
                })
            c_item['divisions'] = divisions
            cursor.execute("""
                SELECT id AS quiz_id, quiz_title, created_at, time_limit, total_questions
                FROM quizzes
                WHERE teacher_id = %s AND course_id = %s
                ORDER BY id ASC
            """, (teacher_id, cid))
            c_item['quizzes'] = cursor.fetchall() or []

        # Parse filter parameters safely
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
        overall_quizzes = cursor.fetchone()['total'] or 0

        # Count distinct questions created by this professor OR belonging to their assigned courses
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
            ) AS prof_questions
        """, (teacher_id, teacher_id))
        overall_questions = cursor.fetchone()['total'] or 0

        # Count ONLY actual submitted student attempts (excludes unattempted/placeholder rows)
        cursor.execute("""
            SELECT COUNT(DISTINCT sqa.attempt_id) AS total
            FROM student_quiz_attempt sqa
            JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id
            JOIN quizzes q ON sqa.quiz_id = q.id
            WHERE q.teacher_id = %s
              AND qa.attempt_status = 'submitted'
              AND qa.submit_time IS NOT NULL
        """, (teacher_id,))
        overall_attempts = cursor.fetchone()['total'] or 0

        # If course or division is not selected, return dashboard KPIs & metadata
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
                "grade_distribution": [
                    {"bracket": "90% - 100%", "label": "Excellent (9.0 - 10.0)", "count": 0, "color": "#10b981"},
                    {"bracket": "75% - 89%", "label": "Good (7.5 - 8.9)", "count": 0, "color": "#3b82f6"},
                    {"bracket": "50% - 74%", "label": "Average (5.0 - 7.4)", "count": 0, "color": "#f59e0b"},
                    {"bracket": "< 50%", "label": "Needs Support (< 5.0)", "count": 0, "color": "#ef4444"}
                ],
                "distribution_total": 0,
                "toughest_question": None,
                "easiest_question": None,
                "progression": [],
                "students_needing_support": [],
                "recent_activity": []
            }

        # 2. Enrolled Students in this course's semester & division
        cursor.execute("""
            SELECT COUNT(DISTINCT psdbs.student_id) AS enrolled
            FROM program_semester_division_batch_student psdbs
            JOIN semester_course sc ON psdbs.semester_id = sc.semester_id
            WHERE sc.course_id = %s AND psdbs.division_id = %s
        """, (course_id, division_id))
        row = cursor.fetchone()
        enrolled_students = row['enrolled'] if row and row['enrolled'] else 0

        # 3. Main Stats Query (Strictly filtered to students in this course's semester & division)
        cohort_filter_sql = """
            sqa.student_id IN (
                SELECT psdbs.student_id
                FROM program_semester_division_batch_student psdbs
                JOIN semester_course sc ON psdbs.semester_id = sc.semester_id
                WHERE sc.course_id = qscd.course_id AND psdbs.division_id = qscd.division_id
            )
        """

        where_clauses = [
            "q.teacher_id = %s",
            "qscd.course_id = %s",
            "qscd.division_id = %s",
            "qa.attempt_status = 'submitted'",
            "qa.submit_time IS NOT NULL",
            cohort_filter_sql
        ]
        params = [teacher_id, course_id, division_id]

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

        # 4. Question Difficulty Insights (Toughest & Easiest)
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

        # 5. Quiz-over-Quiz Progression Line (Filtered to cohort students & submitted attempts)
        progression = []
        cursor.execute(f"""
            SELECT 
                q.id AS quiz_id,
                q.quiz_title,
                COUNT(qa.attempt_id) AS attempt_count,
                ROUND(AVG(qa.total_score), 2) AS average_score,
                MAX(qa.total_score) AS highest_score,
                MIN(qa.total_score) AS lowest_score
            FROM quizzes q
            JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
            LEFT JOIN student_quiz_attempt sqa ON q.id = sqa.quiz_id AND {cohort_filter_sql}
            LEFT JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id
                AND qa.attempt_status = 'submitted'
                AND qa.submit_time IS NOT NULL
            WHERE q.teacher_id = %s AND qscd.course_id = %s AND qscd.division_id = %s
            GROUP BY q.id, q.quiz_title, q.created_at
            ORDER BY q.id ASC
        """, (teacher_id, course_id, division_id))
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

        # 6. Students Needing Support Table (< 50%)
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
                    WHERE {where_sql}
                    GROUP BY sqa.student_id
                    HAVING student_avg < 5.0
                ) AS struggling
                JOIN student s ON struggling.student_id = s.id
                LEFT JOIN user_account ua ON s.id = ua.user_id
                JOIN student_quiz_attempt sqa ON s.id = sqa.student_id
                JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id
                    AND qa.attempt_status = 'submitted'
                    AND qa.submit_time IS NOT NULL
                JOIN quizzes q ON sqa.quiz_id = q.id AND q.teacher_id = %s AND q.course_id = %s
                JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id AND qscd.division_id = %s
                JOIN (
                    SELECT q.id, ROW_NUMBER() OVER (ORDER BY q.id ASC) as num
                    FROM quizzes q
                    JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
                    WHERE q.teacher_id = %s AND qscd.course_id = %s AND qscd.division_id = %s
                ) q_num ON q.id = q_num.id
                GROUP BY s.id, s.enrollment_no, s.f_name, s.l_name, ua.user_name
                ORDER BY avg_score ASC
            """
            cursor.execute(sql_support, tuple(params) + (teacher_id, course_id, division_id, teacher_id, course_id, division_id))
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

        # Count total quizzes by this teacher in this division
        cursor.execute("""
            SELECT COUNT(DISTINCT q.id) AS total_quizzes 
            FROM quizzes q
            JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
            WHERE q.teacher_id = %s AND qscd.course_id = %s AND qscd.division_id = %s
        """, (teacher_id, course_id, division_id))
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
        where_clauses = ["q.teacher_id = %s"]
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
            JOIN student_quiz_attempt sqa ON q.id = sqa.quiz_id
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

    # Check schedule time window
    time_check_query = """
        SELECT quiz_title, start_time, end_time 
        FROM quizzes 
        WHERE quiz_token = %s
    """
    cursor.execute(time_check_query, (token,))
    quiz_meta = cursor.fetchone()

    if not quiz_meta:
        return {'error': 'Quiz not found.'}

    now = datetime.now()
    if quiz_meta['start_time'] and now < quiz_meta['start_time']:
        return {'error': f"Quiz is scheduled to start at {quiz_meta['start_time']}."}
    if quiz_meta['end_time'] and now > quiz_meta['end_time']:
        return {'error': "This quiz schedule has expired."}

    query = """
        SELECT q.quiz_title, qb.id as question_id, qb.question_txt, 
               am.id as option_id, am.option_text
        FROM quizzes q
        JOIN quiz_questions_generated qqg ON q.id = qqg.quiz_id
        JOIN question_bank qb ON qqg.question_id = qb.id
        JOIN answer_map am ON qb.id = am.question_id
        WHERE q.quiz_token = %s
    """
    cursor.execute(query, (token,))
    quiz_info = cursor.fetchall()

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


# ---  Submit Quiz Answers ---

def submit_student_quiz(token, student_id, answers):
    """
    Calculates score and stores attempts in DB.
    answers: dict { question_id: option_id }
    """
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        # 1. Get Quiz ID from Token
        cursor.execute("SELECT id FROM quizzes WHERE quiz_token = %s", (token,))
        quiz = cursor.fetchone()
        if not quiz: return None
        quiz_id = quiz['id']

        # 2. Calculate Score
        total_score = 0
        response_data = [] # List to store tuples for batch insert

        # ❤️❤️❤️
        for q_id, answer_val in answers.items():
            # ✅ THE FIX: Match by ID OR Option Text to support any frontend payload
            cursor.execute("""
                SELECT id, is_correct 
                FROM answer_map 
                WHERE question_id = %s AND (id = %s OR option_text = %s)
                LIMIT 1
            """, (q_id, answer_val, str(answer_val)))
            
            option = cursor.fetchone()
            
            marks = 0
            real_opt_id = None

            if option:
                real_opt_id = option['id'] # Grab the real database ID
                
                # Check if it is correct (handles MySQL TINYINT returns: 1, '1', or True)
                if option['is_correct'] in [1, '1', True, b'\x01']:
                    # Get marks for this question
                    cursor.execute("SELECT marks FROM question_bank WHERE id = %s", (q_id,))
                    q_meta = cursor.fetchone()
                    marks = q_meta['marks'] if (q_meta and q_meta['marks']) else 1
                    total_score += marks
            
            response_data.append((q_id, real_opt_id, marks))

        # 3. Insert into quiz_attempt
        cursor.execute("""
            INSERT INTO quiz_attempt (total_score, attempt_status, submit_time, is_published)
            VALUES (%s, 'Completed', NOW(), FALSE)
        """, (total_score,))
        attempt_id = cursor.lastrowid

        # 4. Link Student -> Quiz -> Attempt
        cursor.execute("""
            INSERT INTO student_quiz_attempt (student_id, quiz_id, attempt_id)
            VALUES (%s, %s, %s)
        """, (student_id, quiz_id, attempt_id))

        # 5. Store Responses with the REAL option ID
        for q_id, real_opt_id, marks in response_data:
            cursor.execute("""
                INSERT INTO attempt_response (attempt_id, question_id, selected_option_id, marks_awarded)
                VALUES (%s, %s, %s, %s)
            """, (attempt_id, q_id, real_opt_id, marks))

        conn.commit()
        return {"score": total_score, "attempt_id": attempt_id}

    except Exception as e:
        conn.rollback()
        print(f"Error submitting quiz: {e}")
        raise e
    finally:
        cursor.close()
        conn.close()

def get_student_attempt_details(attempt_id):
    """
    Fetches the full quiz review: Questions, Selected Options, Correct Options, Colors,
    and topic/unit-level weak-area insights.
    """
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        # 1. Fetch Basic Attempt Info
        cursor.execute("""
            SELECT qa.total_score, qa.submit_time, q.quiz_title, q.total_questions, q.course_id
            FROM quiz_attempt qa
            JOIN student_quiz_attempt sqa ON qa.attempt_id = sqa.attempt_id
            JOIN quizzes q ON sqa.quiz_id = q.id
            WHERE qa.attempt_id = %s
        """, (attempt_id,))
        attempt_meta = cursor.fetchone()

        if not attempt_meta:
            return None

        course_id = attempt_meta.get('course_id')

        # Optional unit titles/topics lookup if syllabus unit rows exist for this course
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

        # 2. Fetch All Responses (Questions + Selected Answer + Unit/Type)
        sql = """
            SELECT
                q.id AS question_id,
                q.question_txt,
                q.question_type,
                q.unit,
                q.marks,
                ar.selected_option_id,
                ar.marks_awarded
            FROM attempt_response ar
            JOIN question_bank q ON ar.question_id = q.id
            WHERE ar.attempt_id = %s
        """
        cursor.execute(sql, (attempt_id,))
        questions = cursor.fetchall() or []

        weak_area_buckets = {}

        # 3. For each question, fetch options and label them (Correct vs Selected)
        for q in questions:
            cursor.execute(
                "SELECT id, option_text, is_correct FROM answer_map WHERE question_id = %s",
                (q['question_id'],)
            )
            options = cursor.fetchall() or []

            formatted_options = []
            for opt in options:
                is_selected = (opt['id'] == q['selected_option_id'])
                is_correct = (opt['is_correct'] == 1)

                status = "neutral"
                if is_selected and is_correct:
                    status = "correct"
                elif is_selected and not is_correct:
                    status = "wrong"
                elif not is_selected and is_correct:
                    status = "missed"

                formatted_options.append({
                    "id": opt['id'],
                    "text": opt['option_text'],
                    "status": status
                })

            q['options'] = formatted_options

            unit_key = str(q['unit']) if q.get('unit') is not None else "General"
            unit_meta = unit_lookup.get(unit_key, {})
            q['unit_title'] = unit_meta.get('unit_title') or f"Unit {unit_key}"
            q['unit_topics'] = unit_meta.get('unit_topics') or ""

            topic_label = (
                f"Unit {unit_key} - {unit_meta['unit_title']}"
                if unit_meta.get('unit_title')
                else f"Unit {unit_key}"
            )

            max_marks = float(q.get('marks') or 0)
            earned_marks = float(q.get('marks_awarded') or 0)
            is_missed_or_wrong = earned_marks < max_marks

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
            if is_missed_or_wrong:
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
            "meta": attempt_meta,
            "questions": questions,
            "weak_areas": weak_areas
        }
    finally:
        cursor.close()
        conn.close()

# 13. Publish Quiz Results to Students
def publish_quiz_results(attempt_ids):
    """
    Updates the quiz_attempt table to set is_published = TRUE for given attempt IDs.
    """
    if not attempt_ids:
        return False
        
    conn = get_db_connection()
    cursor = conn.cursor()
    try:
        # Create placeholders like %s, %s, %s depending on how many students there are
        placeholders = ', '.join(['%s'] * len(attempt_ids))
        
        # SQL to update all selected attempts at once
        sql = f"""
            UPDATE quiz_attempt 
            SET is_published = TRUE 
            WHERE attempt_id IN ({placeholders})
        """
        
        cursor.execute(sql, tuple(attempt_ids))
        conn.commit()
        return True
    except Exception as e:
        conn.rollback()
        print(f"Error publishing quiz results: {e}")
        return False
    finally:
        cursor.close()
        conn.close()

# --- Delete a Student's Attempt ---
def delete_quiz_attempt(attempt_id):
    conn = get_db_connection()
    cursor = conn.cursor()
    try:
        # Delete the detailed responses first (Foreign Key dependency)
        cursor.execute("DELETE FROM attempt_response WHERE attempt_id = %s", (attempt_id,))
        # Delete the link between student and attempt
        cursor.execute("DELETE FROM student_quiz_attempt WHERE attempt_id = %s", (attempt_id,))
        # Delete the attempt record itself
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

# --- Find Students Who Haven't Taken the Quiz ---❤️❤️❤️
def get_pending_students(quiz_id):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        # This clever query finds all students in the course's semester, 
        # and subtracts the ones who already have an attempt recorded!
        sql = """
            SELECT s.f_name, s.l_name, s.enrollment_no, s.email
            FROM student s
            JOIN student_academic_info sai ON s.id = sai.student_id
            JOIN quizzes q ON q.id = %s
            JOIN semester_course sc ON q.course_id = sc.course_id AND sai.semester_id = sc.semester_id
            LEFT JOIN student_quiz_attempt sqa ON s.id = sqa.student_id AND sqa.quiz_id = q.id
            WHERE sqa.attempt_id IS NULL
        """
        cursor.execute(sql, (quiz_id,))
        return cursor.fetchall()
    finally:
        cursor.close()
        conn.close()


# --- Professor's Manage Students Page ---
# def get_professor_course_roster(teacher_id, course_id, division_id=None):
#     """Fetches all students in a specific course and division along with their quizzes attempted, total quizzes, and average quiz score."""
#     conn = get_db_connection()
#     cursor = conn.cursor(pymysql.cursors.DictCursor)
#     try:
#         if division_id:
#             sql = """
#                 SELECT 
#                     s.id as student_id,
#                     COALESCE(s.enrollment_no, CAST(s.id AS CHAR)) as enrollment_no,
#                     COALESCE(TRIM(CONCAT(COALESCE(s.f_name, ''), ' ', COALESCE(s.l_name, ''))), ua.user_name) as student_name,
#                     s.email,
#                     COUNT(DISTINCT qa.attempt_id) as quizzes_attempted,
#                     (
#                         SELECT COUNT(DISTINCT q.id)
#                         FROM quizzes q
#                         JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
#                         WHERE qscd.course_id = %s AND qscd.division_id = %s AND q.teacher_id = %s
#                     ) as total_quizzes,
#                     ROUND(AVG(qa.total_score), 2) as avg_score
#                 FROM student s
#                 JOIN program_semester_division_batch_student psdbs ON s.id = psdbs.student_id
#                 LEFT JOIN user_account ua ON s.id = ua.user_id
#                 LEFT JOIN (
#                     SELECT sqa.student_id, sqa.quiz_id, qa.attempt_id, qa.total_score
#                     FROM student_quiz_attempt sqa
#                     JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id AND qa.attempt_status = 'submitted'
#                     JOIN quizzes q ON sqa.quiz_id = q.id
#                     JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
#                     WHERE qscd.course_id = %s AND qscd.division_id = %s AND q.teacher_id = %s
#                 ) qa ON s.id = qa.student_id
#                 WHERE psdbs.division_id = %s
#                 GROUP BY s.id, s.enrollment_no, student_name, s.email
#                 ORDER BY s.enrollment_no ASC
#             """
#             cursor.execute(sql, (course_id, division_id, teacher_id, course_id, division_id, teacher_id, division_id))
#         else:
#             sql = """
#                 SELECT 
#                     s.id as student_id,
#                     COALESCE(s.enrollment_no, CAST(s.id AS CHAR)) as enrollment_no,
#                     COALESCE(TRIM(CONCAT(COALESCE(s.f_name, ''), ' ', COALESCE(s.l_name, ''))), ua.user_name) as student_name,
#                     s.email,
#                     COUNT(DISTINCT qa.attempt_id) as quizzes_attempted,
#                     (
#                         SELECT COUNT(DISTINCT q.id)
#                         FROM quizzes q
#                         JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
#                         WHERE qscd.course_id = %s AND q.teacher_id = %s
#                     ) as total_quizzes,
#                     ROUND(AVG(qa.total_score), 2) as avg_score
#                 FROM student s
#                 JOIN program_semester_division_batch_student psdbs ON s.id = psdbs.student_id
#                 JOIN teacher_course_division tcd ON psdbs.division_id = tcd.division_id
#                 LEFT JOIN user_account ua ON s.id = ua.user_id
#                 LEFT JOIN (
#                     SELECT sqa.student_id, sqa.quiz_id, qa.attempt_id, qa.total_score
#                     FROM student_quiz_attempt sqa
#                     JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id AND qa.attempt_status = 'submitted'
#                     JOIN quizzes q ON sqa.quiz_id = q.id
#                     WHERE q.course_id = %s AND q.teacher_id = %s
#                 ) qa ON s.id = qa.student_id
#                 WHERE tcd.teacher_id = %s AND tcd.course_id = %s
#                 GROUP BY s.id, s.enrollment_no, student_name, s.email
#                 ORDER BY s.enrollment_no ASC
#             """
#             cursor.execute(sql, (course_id, teacher_id, course_id, teacher_id, teacher_id, course_id))

#         rows = cursor.fetchall() or []
#         roster = []
#         for r in rows:
#             quizzes_attempted = int(r.get('quizzes_attempted') or 0)
#             total_quizzes = int(r.get('total_quizzes') or 0)
#             avg_score = float(r['avg_score']) if r.get('avg_score') is not None else None

#             if quizzes_attempted == 0:
#                 status = "Not Attempted"
#             elif avg_score is not None and avg_score >= 7.5:
#                 status = "Good"
#             elif avg_score is not None and avg_score >= 5.0:
#                 status = "Average"
#             else:
#                 status = "Needs Support"

#             roster.append({
#                 "student_id": r['student_id'],
#                 "enrollment_no": r['enrollment_no'],
#                 "student_name": r['student_name'],
#                 "email": r.get('email') or '',
#                 "quizzes_attempted": quizzes_attempted,
#                 "total_quizzes": total_quizzes,
#                 "quizzes_attempted_display": f"{quizzes_attempted} / {total_quizzes}",
#                 "avg_score": avg_score,
#                 "status": status
#             })
#         return roster
#     except Exception as e:
#         print(f"Error fetching course roster: {e}")
#         return []
#     finally:
#         cursor.close()
#         conn.close()
def get_professor_course_roster(teacher_id, course_id, division_id=None):
    """Fetches students mapped to a specific course's semester and division along with their quiz stats."""
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        if division_id:
            sql = """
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
                        WHERE qscd.course_id = %s AND qscd.division_id = %s AND q.teacher_id = %s
                    ) as total_quizzes,
                    ROUND(AVG(qa.total_score), 2) as avg_score
                FROM student s
                JOIN program_semester_division_batch_student psdbs ON s.id = psdbs.student_id
                JOIN semester_course sc ON psdbs.semester_id = sc.semester_id
                LEFT JOIN user_account ua ON s.id = ua.user_id
                LEFT JOIN (
                    SELECT sqa.student_id, sqa.quiz_id, qa.attempt_id, qa.total_score
                    FROM student_quiz_attempt sqa
                    JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id AND qa.attempt_status = 'submitted'
                    JOIN quizzes q ON sqa.quiz_id = q.id
                    JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
                    WHERE qscd.course_id = %s AND qscd.division_id = %s AND q.teacher_id = %s
                ) qa ON s.id = qa.student_id
                WHERE sc.course_id = %s AND psdbs.division_id = %s
                GROUP BY s.id, s.enrollment_no, student_name, s.email
                ORDER BY s.enrollment_no ASC
            """
            cursor.execute(sql, (course_id, division_id, teacher_id, course_id, division_id, teacher_id, course_id, division_id))
        else:
            sql = """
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
                        WHERE qscd.course_id = %s AND q.teacher_id = %s
                    ) as total_quizzes,
                    ROUND(AVG(qa.total_score), 2) as avg_score
                FROM student s
                JOIN program_semester_division_batch_student psdbs ON s.id = psdbs.student_id
                JOIN semester_course sc ON psdbs.semester_id = sc.semester_id
                JOIN teacher_course_division tcd ON psdbs.division_id = tcd.division_id AND sc.course_id = tcd.course_id
                LEFT JOIN user_account ua ON s.id = ua.user_id
                LEFT JOIN (
                    SELECT sqa.student_id, sqa.quiz_id, qa.attempt_id, qa.total_score
                    FROM student_quiz_attempt sqa
                    JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id AND qa.attempt_status = 'submitted'
                    JOIN quizzes q ON sqa.quiz_id = q.id
                    WHERE q.course_id = %s AND q.teacher_id = %s
                ) qa ON s.id = qa.student_id
                WHERE tcd.teacher_id = %s AND tcd.course_id = %s
                GROUP BY s.id, s.enrollment_no, student_name, s.email
                ORDER BY s.enrollment_no ASC
            """
            cursor.execute(sql, (course_id, teacher_id, course_id, teacher_id, teacher_id, course_id))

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

def get_student_course_history(student_id, teacher_id, course_id):
    """Fetches a specific student's quiz history for the drill-down modal."""
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = """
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
            WHERE sqa.student_id = %s 
              AND gq.teacher_id = %s 
              AND qscd.course_id = %s
            ORDER BY qa.submit_time DESC
        """
        cursor.execute(sql, (student_id, teacher_id, course_id))
        return cursor.fetchall()
    except Exception as e:
        print(f"Error fetching student history: {e}")
        return []
    finally:
        cursor.close()
        conn.close()

def update_manual_grade(attempt_id, new_score):
    """Allows a professor to manually override a quiz grade."""
    conn = get_db_connection()
    cursor = conn.cursor()
    try:
        sql = "UPDATE Quiz_Attempt SET total_score = %s WHERE attempt_id = %s"
        cursor.execute(sql, (new_score, attempt_id))
        conn.commit()
        return True
    except Exception as e:
        print(f"Error updating grade: {e}")
        return False
    finally:
        cursor.close()
        conn.close()

# --- Manage Student ---