from datetime import datetime
from flask import Blueprint, jsonify, session, request
import pymysql
from ..services import quiz_service
from ..extensions import get_db_connection
from .auth import verify_single_device_session

student_bp = Blueprint('student', __name__, url_prefix='/student')


def _enforce_single_device():
    student_id = session.get('id')
    if not student_id:
        return None, (jsonify({"message": "Unauthorized. Please log in."}), 401)

    ok, reason = verify_single_device_session(student_id, enforce_for_students_only=True)
    if not ok:
        session.clear()
        return None, (jsonify({"message": reason, "code": "SESSION_REPLACED"}), 401)

    return student_id, None


# --- 1. Get Student Profile & Active Quizzes ---
@student_bp.route('/dashboard', methods=['GET'])
def student_dashboard():
    student_id, err_resp = _enforce_single_device()
    if err_resp:
        return err_resp

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        info_sql = """
            SELECT semester_id, division_id
            FROM student_academic_info
            WHERE student_id = %s
        """
        cursor.execute(info_sql, (student_id,))
        student_info = cursor.fetchone()

        if not student_info:
            return jsonify([]), 200

        sem_id = student_info['semester_id']
        div_id = student_info['division_id']

        quiz_sql = """
            SELECT
                q.id,
                q.quiz_title,
                q.course,
                ua.user_name AS teacher,
                q.total_questions,
                q.time_limit,
                q.quiz_token,
                q.quiz_status,
                q.created_at,
                q.start_time,
                q.end_time
            FROM quizzes q
            JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
            LEFT JOIN user_account ua ON q.teacher_id = ua.user_id AND ua.role_id = 2
            WHERE
                q.quiz_status = 'Published'
                AND qscd.semester_id = %s
                AND qscd.division_id = %s
                AND q.id NOT IN (
                    SELECT quiz_id FROM student_quiz_attempt WHERE student_id = %s
                )
            ORDER BY q.start_time ASC
        """
        cursor.execute(quiz_sql, (sem_id, div_id, student_id))
        quizzes = cursor.fetchall()

        now = datetime.now()
        active_quizzes = []

        for q in quizzes:
            start_val = q.get('start_time')
            end_val = q.get('end_time')

            if start_val and end_val:
                if isinstance(start_val, str):
                    try:
                        start_val = datetime.fromisoformat(start_val.replace('T', ' ').replace('Z', ''))
                    except ValueError:
                        pass
                if isinstance(end_val, str):
                    try:
                        end_val = datetime.fromisoformat(end_val.replace('T', ' ').replace('Z', ''))
                    except ValueError:
                        pass

                if isinstance(end_val, datetime) and now > end_val:
                    continue

                if isinstance(start_val, datetime) and now < start_val:
                    q['computed_status'] = 'upcoming'
                else:
                    q['computed_status'] = 'available'
            else:
                q['computed_status'] = 'available'

            if isinstance(q.get('created_at'), datetime):
                q['created_at'] = q['created_at'].isoformat()
            if isinstance(q.get('start_time'), datetime):
                q['start_time'] = q['start_time'].isoformat()
            if isinstance(q.get('end_time'), datetime):
                q['end_time'] = q['end_time'].isoformat()

            active_quizzes.append(q)

        return jsonify(active_quizzes), 200

    except Exception as e:
        print(f"Error fetching student dashboard: {e}")
        return jsonify({"message": "Server Error"}), 500
    finally:
        cursor.close()
        conn.close()


# --- 2. Take Quiz (Questions, Options & Restored Draft Answers) ---
@student_bp.route('/take-quiz/<token>', methods=['GET'])
def take_quiz_student_view(token):
    _, err_resp = _enforce_single_device()
    if err_resp:
        return err_resp

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        cursor.execute("SELECT id, quiz_title, time_limit FROM quizzes WHERE quiz_token = %s", (token,))
        quiz = cursor.fetchone()

        if not quiz:
            return jsonify({"message": "Invalid Quiz Token"}), 404

        quiz_id = quiz['id']

        sql = """
            SELECT
                q.id,
                q.question_txt,
                q.question_type,
                q.marks
            FROM quiz_questions_generated qq
            JOIN question_bank q ON qq.question_id = q.id
            WHERE qq.quiz_id = %s
        """
        cursor.execute(sql, (quiz_id,))
        questions = cursor.fetchall()

        for q in questions:
            q['text'] = q['question_txt']
            cursor.execute("SELECT id, option_text FROM answer_map WHERE question_id = %s ORDER BY id ASC", (q['id'],))
            opts = cursor.fetchall()

            formatted_opts = []
            for opt in opts:
                formatted_opts.append({
                    "id": opt['id'],
                    "text": opt['option_text']
                })
            q['options'] = formatted_opts

        # Restore any previously synced draft answers for this student
        saved_answers = {}
        student_id = session.get('id')
        if student_id:
            cursor.execute(
                """
                SELECT question_id, selected_option_id
                FROM quiz_answer_draft
                WHERE student_id = %s AND quiz_id = %s
                """,
                (student_id, quiz_id)
            )
            for row in cursor.fetchall() or []:
                saved_answers[str(row['question_id'])] = row['selected_option_id']

        return jsonify({
            "quiz": quiz,
            "questions": questions,
            "saved_answers": saved_answers
        }), 200

    except Exception as e:
        print(f"Error fetching quiz by token: {e}")
        return jsonify({"message": "Server Error"}), 500
    finally:
        cursor.close()
        conn.close()


# --- 2B. Sliding Window Background Answer Sync (Transaction Later) ---
@student_bp.route('/sync-answers', methods=['POST'])
def sync_student_answers():
    student_id = session.get('id')
    if not student_id:
        return jsonify({"message": "Unauthorized"}), 401

    data = request.get_json() or {}
    token = data.get('token') or data.get('quizId')
    batch = data.get('answers') or []

    if not token or not isinstance(batch, list):
        return jsonify({"message": "Invalid sync payload"}), 400

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        cursor.execute("SELECT id FROM quizzes WHERE quiz_token = %s", (token,))
        quiz = cursor.fetchone()
        if not quiz:
            return jsonify({"message": "Invalid Quiz Token"}), 404

        quiz_id = quiz['id']
        acked_question_ids = []

        upsert_sql = """
            INSERT INTO quiz_answer_draft (student_id, quiz_id, question_id, selected_option_id)
            VALUES (%s, %s, %s, %s)
            ON DUPLICATE KEY UPDATE
                selected_option_id = VALUES(selected_option_id),
                updated_at = NOW()
        """

        for item in batch:
            q_id = item.get('question_id')
            opt_id = item.get('selected_option_id')
            if q_id is not None and opt_id is not None:
                cursor.execute(upsert_sql, (student_id, quiz_id, int(q_id), int(opt_id)))
                acked_question_ids.append(q_id)

        conn.commit()
        return jsonify({
            "status": "ACK",
            "synced_question_ids": acked_question_ids
        }), 200

    except Exception as e:
        conn.rollback()
        print(f"Sync answers error: {e}")
        return jsonify({"message": "Sync failed"}), 500
    finally:
        cursor.close()
        conn.close()


# --- 3. Submit Quiz Answers ---
@student_bp.route('/submit-quiz', methods=['POST'])
def submit_student_quiz_route():
    student_id, err_resp = _enforce_single_device()
    if err_resp:
        return err_resp

    data = request.get_json() or {}
    token = data.get('token') or data.get('quizId')
    answers = data.get('answers')

    if not token or answers is None:
        return jsonify({"message": "Invalid data"}), 400

    try:
<<<<<<< HEAD
        result = quiz_service.submit_student_quiz(token, student_id, answers)

        # Clean up temporary sliding-window drafts after successful submission
        conn = get_db_connection()
        cursor = conn.cursor()
        try:
            cursor.execute(
                """
                DELETE d FROM quiz_answer_draft d
                JOIN quizzes q ON d.quiz_id = q.id
                WHERE d.student_id = %s AND q.quiz_token = %s
                """,
                (student_id, token)
            )
            conn.commit()
        finally:
            cursor.close()
            conn.close()

=======
        result = quiz_service.submit_student_quiz(
            token,
            student_id,
            answers,
        )
>>>>>>> feature-vaidehi
        return jsonify({"message": "Success", "result": result}), 200
    except Exception as e:
        print(f"Submission Error: {e}")
        return jsonify({"message": "Server Error"}), 500


# --- 4. Real-time Proctoring Violation Logger ---
@student_bp.route('/api/quiz/violation', methods=['POST'])
def record_violation():
    data = request.get_json() or {}
    quiz_id = data.get('quizId')
    violation_type = data.get('violationType')
    snapshot = data.get('snapshot')
    student_id = session.get('id') or data.get('studentId') or 0

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        cursor.execute(
            """
            INSERT INTO violations (quiz_id, student_id, violation_type, snapshot, timestamp)
            VALUES (%s, %s, %s, %s, NOW())
            """,
            (quiz_id, student_id, violation_type, snapshot)
        )
        conn.commit()

        cursor.execute(
            "SELECT COUNT(*) AS total FROM violations WHERE quiz_id = %s AND student_id = %s",
            (quiz_id, student_id)
        )
        row = cursor.fetchone()
        current_count = row.get('total', 1) if isinstance(row, dict) else 1

        auto_submit = current_count >= 3

        return jsonify({
            'success': True,
            'violationCount': current_count,
            'autoSubmit': auto_submit
        }), 200
    except Exception as e:
        conn.rollback()
        print(f"Error recording violation: {e}")
        return jsonify({'error': str(e)}), 500
    finally:
        cursor.close()
        conn.close()


# --- 5. Student Quiz Attempt History ---
@student_bp.route('/my-history', methods=['GET'])
def get_student_history():
    student_id, err_resp = _enforce_single_device()
    if err_resp:
        return err_resp

    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        history_sql = """
            SELECT
                qa.attempt_id,
                q.id AS quiz_id,
                q.quiz_title,
                q.course,
                COALESCE(ua.user_name, 'N/A') AS teacher,
                q.total_questions,
                qa.total_score,
                qa.submit_time,
                qa.is_published,
                'Completed' AS status,
                'Completed' AS attempt_status
            FROM student_quiz_attempt sqa
            JOIN quiz_attempt qa ON sqa.attempt_id = qa.attempt_id
            JOIN quizzes q ON sqa.quiz_id = q.id
            LEFT JOIN user_account ua ON q.teacher_id = ua.user_id
            WHERE sqa.student_id = %s

            UNION ALL

            SELECT
                NULL AS attempt_id,
                q.id AS quiz_id,
                q.quiz_title,
                q.course,
                COALESCE(ua.user_name, 'N/A') AS teacher,
                q.total_questions,
                0 AS total_score,
                q.end_time AS submit_time,
                0 AS is_published,
                'Missed' AS status,
                'Missed' AS attempt_status
            FROM quizzes q
            JOIN quiz_semester_course_division qscd ON q.id = qscd.quiz_id
            JOIN student_academic_info sai
                ON qscd.semester_id = sai.semester_id
                AND qscd.division_id = sai.division_id
            LEFT JOIN user_account ua ON q.teacher_id = ua.user_id
            WHERE sai.student_id = %s
              AND LOWER(q.quiz_status) = 'published'
              AND q.end_time < NOW()
              AND q.id NOT IN (
                  SELECT quiz_id FROM student_quiz_attempt WHERE student_id = %s
              )
            ORDER BY submit_time DESC
        """
        cursor.execute(history_sql, (student_id, student_id, student_id))
        history = cursor.fetchall() or []

        for item in history:
            item['is_published'] = bool(item.get('is_published'))
            if isinstance(item.get('submit_time'), datetime):
                item['submit_time'] = item['submit_time'].strftime("%Y-%m-%d %H:%M:%S")

        return jsonify(history), 200
    except Exception as e:
        print(f"Error fetching student history: {e}")
        return jsonify({"message": "Server Error"}), 500
    finally:
        cursor.close()
        conn.close()


# --- 6. Student Attempt Result Breakdown ---
@student_bp.route('/result/<int:attempt_id>', methods=['GET'])
def get_attempt_result(attempt_id):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        user_id, err_resp = _enforce_single_device()
        if err_resp:
            return err_resp

        role = (session.get('role') or '').lower()

        cursor.execute(
            """
            SELECT qa.attempt_id, sqa.student_id, qa.is_published
            FROM quiz_attempt qa
            JOIN student_quiz_attempt sqa ON qa.attempt_id = sqa.attempt_id
            WHERE qa.attempt_id = %s
            """,
            (attempt_id,)
        )
        attempt = cursor.fetchone()

        if not attempt:
            return jsonify({"message": "Result not found"}), 404

        if role not in ('professor', 'admin'):
            if attempt['student_id'] != user_id:
                return jsonify({"message": "Forbidden"}), 403
            if not attempt.get('is_published'):
                return jsonify({"message": "Result has not been published yet"}), 403

        data = quiz_service.get_student_attempt_details(attempt_id)
        if not data:
            return jsonify({"message": "Result data not found"}), 404

        return jsonify(data), 200

    except Exception as e:
        print(f"Error fetching result: {e}")
        return jsonify({"message": f"Server Error: {str(e)}"}), 500
    finally:
        cursor.close()
        conn.close()