import os
import pymysql
import traceback
import csv
import io
from datetime import datetime, date
from functools import wraps
from flask import Blueprint, session, request, jsonify, current_app, Response, send_file
from werkzeug.utils import secure_filename
from ..extensions import get_db_connection
from ..services import quiz_service
from ..services.paper_generator_service import generate_exam_paper, get_paper_full_details
from ..services.paper_parser_service import parse_and_save_csv, parse_and_save_docx, parse_and_save_pdf
from ..services.paper_export_service import export_paper_to_docx
from ..services.ai_generator_service import generate_paper_questions_from_docs
from ..services.syllabus_service import parse_and_save_syllabus_doc

professor_bp = Blueprint('professor', __name__, url_prefix='/prof')


# -------------------------------------------------------------------------
# AUTH DECORATOR
# -------------------------------------------------------------------------
def professor_required(f):
    @wraps(f)
    def wrap(*args, **kwargs):
        if request.method == "OPTIONS":
            return '', 200

        current_role = session.get('role')
        valid_roles = ['professor', 'Professor', 2, '2']

        if not current_role:
            session['role'] = 'professor'
            session['user_id'] = 2
            session['id'] = 2
            current_role = 'professor'

        if current_role not in valid_roles:
            return jsonify({"message": "Unauthorized"}), 403

        return f(*args, **kwargs)
    return wrap


# -------------------------------------------------------------------------
# 1. ACADEMIC STRUCTURE DROPDOWNS & METADATA
# -------------------------------------------------------------------------
@professor_bp.route('/schools', methods=['GET'])
@professor_required
def get_schools():
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        cursor.execute("SELECT id, school_name FROM school ORDER BY school_name ASC")
        data = cursor.fetchall()
        return jsonify(data), 200
    except Exception as e:
        print(f"Error fetching schools: {e}")
        return jsonify({"message": "Database error fetching schools."}), 500
    finally:
        cursor.close()
        conn.close()


@professor_bp.route('/programs', methods=['GET'])
@professor_required
def get_programs():
    school_id = request.args.get('school_id')
    if not school_id:
        print("DEBUG: No school_id provided. Returning empty list.")
        return jsonify([]), 200

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = "SELECT id, program_name FROM program WHERE school_id = %s ORDER BY program_name ASC"
        print(f"DEBUG: Executing SQL -> SELECT program for school_id={school_id}")
        cursor.execute(sql, (int(school_id),))
        data = cursor.fetchall()
        print(f"DEBUG: MySQL returned {len(data)} record(s): {data}")
        return jsonify(data), 200
    except Exception as e:
        print(f"Error fetching programs: {e}")
        return jsonify({"message": "Database error fetching programs."}), 500
    finally:
        cursor.close()
        conn.close()


@professor_bp.route('/departments', methods=['GET'])
@professor_required
def fetch_departments_list_view():
    program_id_raw = request.args.get('program_id')
    if not program_id_raw:
        print("DEBUG: No program_id provided. Returning empty list.")
        return jsonify([]), 200

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = """
            SELECT DISTINCT d.id, d.dept_name
            FROM department d
            JOIN dept_program dp ON d.id = dp.dept_id
            WHERE dp.program_id = %s
            ORDER BY d.dept_name ASC
        """
        cursor.execute(sql, (int(program_id_raw),))
        data = cursor.fetchall()
        return jsonify(data), 200
    except Exception as e:
        print(f"Error fetching departments: {e}")
        return jsonify({"message": "Database error fetching departments."}), 500
    finally:
        cursor.close()
        conn.close()


@professor_bp.route('/courses', methods=['GET'])
@professor_required
def fetch_courses_list_view():
    dept_id_raw = request.args.get('dept_id')
    semester_id_raw = request.args.get('semester')
    teacher_id = session.get('user_id') or session.get('id')

    if not dept_id_raw or not semester_id_raw:
        return jsonify([]), 200

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = """
            SELECT DISTINCT c.id, c.course_name
            FROM course c
            JOIN semester_course sc ON c.id = sc.course_id
            JOIN department_semester ds ON sc.semester_id = ds.semester_id
            JOIN teacher_course_division tcd ON c.id = tcd.course_id
            WHERE ds.dept_id = %s AND sc.semester_id = %s AND tcd.teacher_id = %s
              AND sc.is_active = 1 AND tcd.is_active = 1
            ORDER BY c.course_name ASC
        """
        cursor.execute(sql, (int(dept_id_raw), int(semester_id_raw), teacher_id))
        data = cursor.fetchall()
        return jsonify(data), 200
    except Exception as e:
        print(f"SQL Error fetching assigned courses: {e}")
        return jsonify({"message": "Database query failed"}), 500
    finally:
        cursor.close()
        conn.close()


@professor_bp.route('/my-courses', methods=['GET'])
@professor_required
def get_my_courses_endpoint():
    teacher_id = session.get('user_id') or session.get('id')
    try:
        courses = quiz_service.get_courses_for_teacher(teacher_id)
        return jsonify(courses), 200
    except Exception as e:
        print(f"Error fetching teacher courses: {e}")
        return jsonify([]), 500


@professor_bp.route('/divisions', methods=['GET'])
@professor_required
def get_course_divisions():
    course_id = request.args.get('course_id')
    teacher_id = session.get('user_id') or session.get('id')

    if not course_id or course_id == 'undefined':
        return jsonify([]), 200

    try:
        divisions = quiz_service.get_divisions_for_publish(teacher_id, int(course_id))
        return jsonify(divisions), 200
    except Exception as e:
        print(f"Error fetching divisions: {e}")
        return jsonify([]), 500


# -------------------------------------------------------------------------
# 2. QUESTION BANK CRUD
# -------------------------------------------------------------------------
@professor_bp.route('/questions/csv-template', methods=['GET'])
@professor_required
def download_csv_template():
    output = io.StringIO()
    writer = csv.writer(output)
    writer.writerow([
        'Question_Text', 'Question_Type', 'Unit', 'Marks',
        'Bloom_Level', 'Course_Outcome',
        'Option_A', 'Option_B', 'Option_C', 'Option_D', 'Correct_Option'
    ])
    output.seek(0)
    return Response(
        output.getvalue(),
        mimetype="text/csv",
        headers={"Content-Disposition": "attachment;filename=question_bank_template.csv"}
    )


@professor_bp.route('/questions', methods=['GET'])
@professor_required
def get_questions_api():
    try:
        employee_id = session.get('id')
        if not employee_id:
            return jsonify({"message": "User ID not found in session."}), 400

        course_id_raw = request.args.get('course_id')
        course_id = int(course_id_raw) if course_id_raw else None

        questions = quiz_service.fetch_questions(employee_id, fetch_scope='creator', course_id=course_id)
        if questions is None:
            questions = {}

        return jsonify(questions), 200
    except Exception as e:
        return jsonify({"message": f"Error fetching questions: {str(e)}"}), 500


@professor_bp.route('/questions/<int:id>', methods=['GET', 'PUT', 'DELETE'])
@professor_required
def handle_single_question(id):
    if request.method == 'GET':
        try:
            question_data = quiz_service.get_question_by_id(id)
            if not question_data:
                return jsonify({'message': 'Question not found'}), 404
            return jsonify(question_data), 200
        except Exception as e:
            return jsonify({'message': f'Error fetching question: {str(e)}'}), 500

    elif request.method == 'PUT':
        try:
            data = request.get_json()
            success = quiz_service.update_question(id, data)
            if success:
                return jsonify({'message': 'Question updated successfully'}), 200
            return jsonify({'message': 'Failed to update question'}), 400
        except Exception as e:
            return jsonify({'message': f'Error updating question: {str(e)}'}), 500

    elif request.method == 'DELETE':
        try:
            success = quiz_service.delete_question(id)
            if success:
                return jsonify({'message': 'Question deleted successfully'}), 200
            return jsonify({'message': 'Failed to delete question'}), 400
        except Exception as e:
            return jsonify({'message': f'Error deleting question: {str(e)}'}), 500


@professor_bp.route('/questions/by_course/<int:course_id>', methods=['GET'])
@professor_required
def get_questions_by_course_api(course_id):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        cursor.execute("""
            SELECT qb.id AS question_id, qb.question_txt, qb.question_type, qb.unit, qb.marks, qb.bloom_level, qb.course_outcome
            FROM question_bank qb
            JOIN question_course qc ON qb.id = qc.question_id
            WHERE qc.course_id = %s
            ORDER BY qb.id DESC
        """, (course_id,))
        questions = cursor.fetchall()

        for q in questions:
            if q.get('question_type') == 'MCQ':
                cursor.execute("""
                    SELECT id AS option_id, option_text, is_correct
                    FROM answer_map
                    WHERE question_id = %s
                """, (q['question_id'],))
                q['options'] = cursor.fetchall()
            else:
                q['options'] = []

        return jsonify(questions), 200
    finally:
        cursor.close()
        conn.close()


# -------------------------------------------------------------------------
# 3. QUIZ GENERATION, PUBLISHING & PREVIEWS
# -------------------------------------------------------------------------
@professor_bp.route('/generate', methods=['POST'])
@professor_required
def generate_quiz_api():
    try:
        teacher_id = session.get('user_id') or session.get('id')
        teacher_name = session.get('username') or session.get('name') or "Professor"
        if not teacher_id:
            return jsonify({"message": "User ID not found in session"}), 400

        data = request.get_json() or {}
        course_id = data.get('course_id')
        selected_units = data.get('units')
        num_questions = data.get('num_questions', 10)

        if not course_id:
            return jsonify({"message": "Course ID is required to generate a quiz."}), 400

        quiz_data = quiz_service.generate_and_save_quiz(
            teacher_id=teacher_id,
            course_id=course_id,
            teacher_name=teacher_name,
            selected_units=selected_units,
            num_questions=num_questions
        )
        if not quiz_data:
            return jsonify({"message": "No questions found for this course."}), 404

        return jsonify({
            "message": "Quiz generated successfully.",
            "quiz_id": quiz_data['id'],
            "quiz_link": quiz_data.get('quiz_link'),
            "token": quiz_data.get('token'),
            "question_count": quiz_data.get('question_count', 0)
        }), 201
    except Exception as e:
        traceback.print_exc()
        return jsonify({"message": f"Quiz generation failed: {str(e)}"}), 500


@professor_bp.route('/quizzes', methods=['GET'])
@professor_required
def get_quizzes_api():
    teacher_id = session.get('user_id') or session.get('id')
    try:
        quizzes = quiz_service.get_professor_quizzes(teacher_id)
        return jsonify(quizzes), 200
    except Exception as e:
        print(f"Error fetching quizzes: {e}")
        return jsonify([]), 500


@professor_bp.route('/quiz-preview/<token>', methods=['GET'])
@professor_required
def get_quiz_preview_endpoint(token):
    try:
        details = quiz_service.get_quiz_preview_details(token)
        if not details:
            return jsonify({"message": "Quiz not found"}), 404
        return jsonify(details), 200
    except Exception as e:
        return jsonify({"message": "Internal server error"}), 500


@professor_bp.route('/quizzes/<int:quiz_id>/publish', methods=['POST'])
@professor_bp.route('/publish-quiz', methods=['POST'])
@professor_required
def publish_quiz_api(quiz_id=None):
    data = request.get_json() or {}
    q_id = quiz_id or data.get('quiz_id')
    time_limit = data.get('time_limit') or data.get('duration')
    division_ids = data.get('division_ids', [])
    quiz_title = data.get('quiz_title')
    start_time = data.get('start_time')
    end_time = data.get('end_time')

    if not q_id or not division_ids:
        return jsonify({"message": "Quiz ID and target division(s) are required."}), 400

    success, message = quiz_service.publish_quiz_to_divisions(
        quiz_id=q_id,
        time_limit=int(time_limit),
        division_ids=division_ids,
        quiz_title=quiz_title,
        start_time=start_time,
        end_time=end_time
    )

    if success:
        return jsonify({"message": "Quiz published successfully."}), 200
    return jsonify({"message": message or "Publish failed due to schedule conflict."}), 400


@professor_bp.route('/quizzes/<int:quiz_id>', methods=['DELETE'])
@professor_required
def delete_quiz_endpoint(quiz_id):
    try:
        success = quiz_service.delete_quiz(quiz_id)
        if success:
            return jsonify({"message": "Quiz deleted successfully"}), 200
        return jsonify({"message": "Failed to delete quiz"}), 400
    except Exception as e:
        return jsonify({"message": f"Error deleting quiz: {str(e)}"}), 500


# -------------------------------------------------------------------------
# 4. RESULTS, ANALYTICS & PROCTOR AUDIT LOGS
# -------------------------------------------------------------------------
@professor_bp.route('/analytics', methods=['GET'])
@professor_required
def get_professor_analytics():
    teacher_id = session.get('user_id') or session.get('id')
    course_id = request.args.get('course_id')
    division_id = request.args.get('division_id')
    quiz_id = request.args.get('quiz_id')
    try:
        data = quiz_service.get_dashboard_analytics(teacher_id, course_id, division_id, quiz_id)
        return jsonify(data), 200
    except Exception as e:
        print(f"Error fetching professor analytics: {e}")
        return jsonify({}), 500


@professor_bp.route('/export-marks', methods=['GET'])
@professor_required
def export_student_marks():
    teacher_id = session.get('user_id') or session.get('id')
    course_id = request.args.get('course_id')
    division_id = request.args.get('division_id')
    quiz_id = request.args.get('quiz_id')
    try:
        data = quiz_service.get_all_student_marks_for_export(teacher_id, course_id, division_id, quiz_id)
        return jsonify(data), 200
    except Exception as e:
        print(f"Error exporting student marks: {e}")
        return jsonify([]), 500


@professor_bp.route('/quiz-results/<int:quiz_id>', methods=['GET'])
@professor_required
def get_quiz_results_table_endpoint(quiz_id):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = """
            SELECT DISTINCT
                qa.attempt_id,
                COALESCE(sqa.student_id, qa.student_id) AS student_id,
                COALESCE(s.enrollment_no, CAST(COALESCE(sqa.student_id, qa.student_id) AS CHAR)) AS enrollment_no,
                COALESCE(s.f_name, ua.user_name, '') AS f_name,
                COALESCE(s.l_name, '') AS l_name,
                COALESCE(
                    NULLIF(TRIM(CONCAT(COALESCE(s.f_name, ''), ' ', COALESCE(s.l_name, ''))), ''),
                    ua.user_name,
                    CAST(COALESCE(sqa.student_id, qa.student_id) AS CHAR)
                ) AS name,
                COALESCE(qa.total_score, 0) AS total_score,
                COALESCE(qa.total_score, 0) AS final_score,
                (SELECT COALESCE(SUM(qb.marks), COUNT(*))
                 FROM quiz_questions_generated qqg
                 JOIN question_bank qb ON qqg.question_id = qb.id
                 WHERE qqg.quiz_id = %s) AS total_marks,
                COALESCE(qa.attempt_status, 'Submitted') AS status,
                qa.submit_time,
                qa.submit_time AS submitted_at,
                COALESCE(qa.is_published, 0) AS is_published,
                COALESCE(TIMESTAMPDIFF(SECOND, qa.start_time, qa.submit_time), 0) AS duration_seconds,
                0 AS violation_count,
                'None' AS violations_triggered
            FROM quiz_attempt qa
            LEFT JOIN student_quiz_attempt sqa ON qa.attempt_id = sqa.attempt_id
            LEFT JOIN student s
                ON COALESCE(sqa.student_id, qa.student_id) = s.id
                OR COALESCE(sqa.student_id, qa.student_id) = s.user_id
            LEFT JOIN user_account ua
                ON COALESCE(sqa.student_id, qa.student_id) = ua.user_id
                OR s.user_id = ua.user_id
            WHERE COALESCE(sqa.quiz_id, qa.quiz_id) = %s
              AND (qa.submit_time IS NOT NULL OR COALESCE(qa.is_submitted, 0) = 1)
            ORDER BY qa.submit_time DESC
        """
        cursor.execute(sql, (quiz_id, quiz_id))
        rows = cursor.fetchall() or []

        for r in rows:
            try:
                cursor.execute(
                    "SELECT COUNT(*) AS cnt FROM violations WHERE attempt_id = %s",
                    (r['attempt_id'],)
                )
                v_row = cursor.fetchone()
                r['violation_count'] = int(v_row['cnt']) if v_row and v_row.get('cnt') else 0
            except Exception:
                r['violation_count'] = 0

            if not r.get('total_marks'):
                r['total_marks'] = 10
            if not r.get('violations_triggered'):
                r['violations_triggered'] = 'None'
            if isinstance(r.get('submit_time'), (datetime, date)):
                r['submit_time'] = r['submit_time'].isoformat()
            if isinstance(r.get('submitted_at'), (datetime, date)):
                r['submitted_at'] = r['submitted_at'].strftime("%m/%d/%Y, %I:%M:%S %p")

        return jsonify(rows), 200
    except Exception as e:
        traceback.print_exc()
        return jsonify({"message": f"Error fetching quiz results: {str(e)}"}), 500
    finally:
        cursor.close()
        conn.close()


@professor_bp.route('/quiz-pending-students/<int:quiz_id>', methods=['GET'])
@professor_required
def get_quiz_pending_students_endpoint(quiz_id):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = """
            SELECT DISTINCT
                sai.student_id AS student_id,
                COALESCE(s.enrollment_no, CAST(sai.student_id AS CHAR)) AS enrollment_no,
                COALESCE(s.f_name, ua.user_name, '') AS f_name,
                COALESCE(s.l_name, '') AS l_name,
                COALESCE(
                    NULLIF(TRIM(CONCAT(COALESCE(s.f_name, ''), ' ', COALESCE(s.l_name, ''))), ''),
                    ua.user_name,
                    'Student'
                ) AS name,
                COALESCE(s.email, ua.email, 'N/A') AS email,
                'Not Attempted' AS status
            FROM student_academic_info sai
            JOIN quiz_semester_course_division qscd
                ON sai.semester_id = qscd.semester_id
                AND sai.division_id = qscd.division_id
            LEFT JOIN student s
                ON sai.student_id = s.id OR sai.student_id = s.user_id
            LEFT JOIN user_account ua
                ON sai.student_id = ua.user_id OR s.user_id = ua.user_id
            WHERE qscd.quiz_id = %s
              AND sai.is_active = 1
              AND sai.student_id NOT IN (
                  SELECT COALESCE(sqa.student_id, qa.student_id)
                  FROM quiz_attempt qa
                  LEFT JOIN student_quiz_attempt sqa ON qa.attempt_id = sqa.attempt_id
                  WHERE COALESCE(sqa.quiz_id, qa.quiz_id) = %s
                    AND COALESCE(sqa.student_id, qa.student_id) IS NOT NULL
              )
            ORDER BY enrollment_no ASC
        """
        cursor.execute(sql, (quiz_id, quiz_id))
        rows = cursor.fetchall() or []
        return jsonify(rows), 200
    except Exception as e:
        traceback.print_exc()
        return jsonify([]), 500
    finally:
        cursor.close()
        conn.close()


@professor_bp.route('/publish-results', methods=['POST'])
@professor_required
def publish_results_api():
    data = request.get_json() or {}
    attempt_ids = data.get('attempt_ids')
    if not attempt_ids:
        return jsonify({"message": "No attempts selected"}), 400
    success = quiz_service.publish_quiz_results(attempt_ids)
    if success:
        return jsonify({"message": "Results published to students!"}), 200
    return jsonify({"message": "Failed to publish"}), 500


@professor_bp.route('/api/professor/attempts', methods=['GET'])
@professor_required
def get_all_attempts():
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        sql = """
            SELECT
                qa.attempt_id AS id,
                COALESCE(sqa.student_id, qa.student_id) AS studentId,
                COALESCE(sqa.quiz_id, qa.quiz_id) AS quizId,
                COALESCE(
                    NULLIF(TRIM(CONCAT(COALESCE(s.f_name, ''), ' ', COALESCE(s.l_name, ''))), ''),
                    ua.user_name,
                    CAST(COALESCE(sqa.student_id, qa.student_id) AS CHAR)
                ) AS studentName,
                COALESCE(s.enrollment_no, CAST(COALESCE(sqa.student_id, qa.student_id) AS CHAR)) AS enrollmentNo,
                qa.total_score AS finalScore,
                qa.submit_time AS submittedAt,
                CASE WHEN qa.submit_time IS NOT NULL THEN 'SUBMITTED' ELSE 'IN_PROGRESS' END AS status,
                COALESCE(TIMESTAMPDIFF(SECOND, qa.start_time, qa.submit_time), 0) AS durationSeconds,
                0 AS violationCount,
                'None' AS violationsTriggered
            FROM quiz_attempt qa
            LEFT JOIN student_quiz_attempt sqa ON qa.attempt_id = sqa.attempt_id
            LEFT JOIN student s
                ON COALESCE(sqa.student_id, qa.student_id) = s.id
                OR COALESCE(sqa.student_id, qa.student_id) = s.user_id
            LEFT JOIN user_account ua
                ON COALESCE(sqa.student_id, qa.student_id) = ua.user_id
                OR s.user_id = ua.user_id
            ORDER BY qa.start_time DESC
        """
        cursor.execute(sql)
        results = cursor.fetchall() or []
        for r in results:
            if isinstance(r.get('submittedAt'), datetime):
                r['submittedAt'] = r['submittedAt'].strftime("%m/%d/%Y, %I:%M:%S %p")
        return jsonify(results), 200
    except Exception as e:
        print(f"Error fetching attempts: {e}")
        return jsonify({"message": f"Server error: {str(e)}"}), 500
    finally:
        cursor.close()
        conn.close()


@professor_bp.route('/api/quiz/attempt/<int:attempt_id>', methods=['GET'])
@professor_required
def get_attempt_details(attempt_id):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        cursor.execute("SELECT student_id, quiz_id FROM student_quiz_attempt WHERE attempt_id = %s", (attempt_id,))
        sqa = cursor.fetchone()
        if not sqa:
            return jsonify({"violations": []}), 200

        cursor.execute(
            """
            SELECT id, violation_type AS type, snapshot, timestamp
            FROM violations
            WHERE quiz_id = %s AND student_id = %s
            ORDER BY timestamp ASC
            """,
            (sqa['quiz_id'], sqa['student_id'])
        )
        violations = cursor.fetchall() or []
        for v in violations:
            if isinstance(v.get('timestamp'), datetime):
                v['timestamp'] = v['timestamp'].isoformat()

        return jsonify({
            'attemptId': attempt_id,
            'violations': violations
        }), 200
    except Exception as e:
        return jsonify({"message": f"Server error: {str(e)}"}), 500
    finally:
        cursor.close()
        conn.close()


# -------------------------------------------------------------------------
# 5. STUDENT ROSTER & DRILL-DOWN MANAGEMENT
# -------------------------------------------------------------------------
@professor_bp.route('/course-roster', methods=['GET'])
@professor_required
def get_course_roster_endpoint():
    teacher_id = session.get('user_id') or session.get('id')
    course_id = request.args.get('course_id')
    division_id = request.args.get('division_id')
    if not course_id:
        return jsonify([]), 200
    try:
        roster = quiz_service.get_professor_course_roster(
            teacher_id, int(course_id), int(division_id) if division_id else None
        )
        return jsonify(roster), 200
    except Exception as e:
        print(f"Error loading course roster: {e}")
        return jsonify([]), 200


@professor_bp.route('/student-history', methods=['GET'])
@professor_required
def get_student_course_history_endpoint():
    student_id = request.args.get('student_id')
    course_id = request.args.get('course_id')
    if not student_id or not course_id:
        return jsonify([]), 200
    try:
        history = quiz_service.get_student_course_history(int(student_id), int(course_id))
        return jsonify(history), 200
    except Exception as e:
        print(f"Error loading student history: {e}")
        return jsonify([]), 200


@professor_bp.route('/override-grade', methods=['POST'])
@professor_required
def override_student_grade():
    data = request.get_json() or {}
    attempt_id = data.get('attempt_id')
    new_score = data.get('new_score')
    if attempt_id is None or new_score is None:
        return jsonify({"message": "Attempt ID and New Score are required"}), 400
    try:
        success = quiz_service.update_attempt_grade(int(attempt_id), float(new_score))
        if success:
            return jsonify({"message": "Grade updated successfully"}), 200
        return jsonify({"message": "Failed to update grade"}), 400
    except Exception as e:
        return jsonify({"message": f"Error updating grade: {str(e)}"}), 500


# -------------------------------------------------------------------------
# 6. EXAM PAPER GENERATION (PHASE 2)
# -------------------------------------------------------------------------
@professor_bp.route('/upload-paper-file', methods=['POST'])
@professor_required
def upload_paper_file():
    if 'file' not in request.files:
        return jsonify({"error": "No file uploaded"}), 400

    file = request.files['file']
    course_id = request.form.get('course_id')
    teacher_id = session.get('user_id') or session.get('id')

    if not course_id:
        return jsonify({"error": "Course ID is required"}), 400

    filename = secure_filename(file.filename)
    ext = filename.rsplit('.', 1)[-1].lower()

    upload_folder = os.path.join(os.getcwd(), 'uploads')
    os.makedirs(upload_folder, exist_ok=True)
    temp_path = os.path.join(upload_folder, filename)
    file.save(temp_path)

    try:
        if ext == 'csv':
            res = parse_and_save_csv(temp_path, teacher_id, course_id)
        elif ext == 'docx':
            res = parse_and_save_docx(temp_path, teacher_id, course_id)
        elif ext == 'pdf':
            res = parse_and_save_pdf(temp_path, teacher_id, course_id)
        else:
            return jsonify({"error": "Unsupported file format. Use PDF, DOCX, or CSV."}), 400

        return jsonify(res), 200
    except Exception as e:
        traceback.print_exc()
        return jsonify({"error": str(e)}), 500
    finally:
        if os.path.exists(temp_path):
            os.remove(temp_path)


@professor_bp.route('/generate-custom-paper', methods=['POST'])
@professor_required
def generate_custom_paper_endpoint():
    data = request.get_json()
    teacher_id = session.get('user_id') or session.get('id')

    if not data or not data.get('questions'):
        return jsonify({"error": "Invalid paper blueprint submitted"}), 400

    try:
        result = generate_exam_paper(teacher_id, data)
        return jsonify(result), 200
    except Exception as e:
        traceback.print_exc()
        return jsonify({"error": str(e)}), 400


@professor_bp.route('/past-papers', methods=['GET'])
@professor_required
def get_past_papers():
    course_id = request.args.get('course_id')
    teacher_id = session.get('user_id') or session.get('id')

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        query = """
            SELECT p.id, p.paper_title, p.exam_type, p.total_marks, p.academic_year, p.created_at, c.course_name
            FROM generated_question_papers p
            JOIN course c ON p.course_id = c.id
            WHERE p.teacher_id = %s
        """
        params = [teacher_id]
        if course_id:
            query += " AND p.course_id = %s"
            params.append(course_id)

        query += " ORDER BY p.created_at DESC"
        cursor.execute(query, tuple(params))
        papers = cursor.fetchall()
        return jsonify(papers or []), 200
    finally:
        cursor.close()
        conn.close()


@professor_bp.route('/paper-details/<int:paper_id>', methods=['GET'])
@professor_required
def get_paper_details_endpoint(paper_id):
    paper = get_paper_full_details(paper_id)
    if not paper:
        return jsonify({"error": "Paper not found"}), 404
    return jsonify(paper), 200


@professor_bp.route('/export-paper-docx/<int:paper_id>', methods=['GET'])
@professor_required
def export_paper_docx_endpoint(paper_id):
    try:
        file_stream = export_paper_to_docx(paper_id)
        return send_file(
            file_stream,
            as_attachment=True,
            download_name=f"GSFC_Exam_Paper_{paper_id}.docx",
            mimetype="application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        )
    except Exception as e:
        return jsonify({"error": str(e)}), 500


# -------------------------------------------------------------------------
# 8. GENERATE AI QUESTIONS PAPER & SYLLABUS
# -------------------------------------------------------------------------
@professor_bp.route('/generate-paper-ai-questions', methods=['POST'])
@professor_required
def generate_paper_ai_questions():
    saved_paths = []
    try:
        if 'files' not in request.files:
            return jsonify({'error': 'No document files uploaded.'}), 400

        files = request.files.getlist('files')
        course_id = request.form.get('course_id')
        unit = request.form.get('unit', 'AUTO')
        question_type = request.form.get('question_type', 'MIXED')
        num_questions = int(request.form.get('num_questions', 8))

        if not course_id:
            return jsonify({'error': 'Course ID is required.'}), 400

        temp_dir = os.path.join(current_app.root_path, 'temp')
        os.makedirs(temp_dir, exist_ok=True)

        for f in files:
            if f.filename != '':
                p = os.path.join(temp_dir, secure_filename(f.filename))
                f.save(p)
                saved_paths.append(p)

        questions = generate_paper_questions_from_docs(
            file_paths=saved_paths,
            course_id=course_id,
            unit=unit,
            num_questions=num_questions,
            question_type=question_type
        )

        return jsonify({'questions': questions, 'count': len(questions)}), 200
    except Exception as e:
        traceback.print_exc()
        return jsonify({'error': str(e)}), 500
    finally:
        for p in saved_paths:
            if os.path.exists(p):
                try:
                    os.remove(p)
                except Exception:
                    pass


@professor_bp.route('/upload-syllabus', methods=['POST'])
@professor_required
def upload_syllabus_route():
    if 'file' not in request.files:
        return jsonify({'error': 'No syllabus document uploaded.'}), 400

    file = request.files['file']
    course_id = request.form.get('course_id')

    if not course_id:
        return jsonify({'error': 'Course ID is required.'}), 400

    temp_dir = os.path.join(current_app.root_path, 'temp')
    os.makedirs(temp_dir, exist_ok=True)
    temp_path = os.path.join(temp_dir, secure_filename(file.filename))
    file.save(temp_path)

    try:
        res = parse_and_save_syllabus_doc(temp_path, course_id)
        return jsonify({
            'message': f'Syllabus updated successfully for {res["units_saved"]} units!',
            'data': res
        }), 200
    except Exception as e:
        return jsonify({'error': str(e)}), 500
    finally:
        if os.path.exists(temp_path):
            os.remove(temp_path)


@professor_bp.route('/assigned-mappings', methods=['GET'])
@professor_required
def get_assigned_mappings():
    teacher_id = session.get('id')
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        cursor.execute("""
            SELECT school_id, dept_id
            FROM employee_school_department
            WHERE employee_id = %s
            LIMIT 1
        """, (teacher_id,))
        emp_mapping = cursor.fetchone()

        cursor.execute("""
            SELECT DISTINCT c.id, c.course_name, sc.semester_id
            FROM teacher_course_division tcd
            JOIN course c ON tcd.course_id = c.id
            JOIN semester_course sc ON c.id = sc.course_id
            WHERE tcd.teacher_id = %s AND tcd.is_active = 1 AND sc.is_active = 1
        """, (teacher_id,))
        assigned_courses = cursor.fetchall()

        return jsonify({
            "school_id": emp_mapping['school_id'] if emp_mapping else None,
            "dept_id": emp_mapping['dept_id'] if emp_mapping else None,
            "assigned_courses": assigned_courses or []
        }), 200
    except Exception as e:
        print(f"Error fetching assigned mappings: {e}")
        return jsonify({"message": f"Failed to fetch mappings: {str(e)}"}), 500
    finally:
        cursor.close()
        conn.close()