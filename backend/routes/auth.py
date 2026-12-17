import uuid
from flask import Blueprint, request, jsonify, session
from ..services.auth_service import AuthService
from ..extensions import get_db_connection
import pymysql

auth_bp = Blueprint('auth', __name__, url_prefix='/auth')
auth_service = AuthService()

SESSION_TIMEOUT_MINUTES = 30


def _get_client_ip():
    forwarded = (request.headers.get('X-Forwarded-For') or '').split(',')[0].strip()
    if forwarded:
        return forwarded
    return (request.remote_addr or '').strip()


def _ensure_single_device_columns(cursor):
    cursor.execute("SHOW COLUMNS FROM user_account")
    existing_cols = {row['Field'] for row in cursor.fetchall()}

    alter_statements = []
    if 'active_login_token' not in existing_cols:
        alter_statements.append("ADD COLUMN active_login_token VARCHAR(128) NULL")
    if 'active_device_id' not in existing_cols:
        alter_statements.append("ADD COLUMN active_device_id VARCHAR(128) NULL")
    if 'active_login_ip' not in existing_cols:
        alter_statements.append("ADD COLUMN active_login_ip VARCHAR(64) NULL")
    if 'last_login_at' not in existing_cols:
        alter_statements.append("ADD COLUMN last_login_at DATETIME NULL")

    for stmt in alter_statements:
        cursor.execute(f"ALTER TABLE user_account {stmt}")


def _resolve_account_user_id(user, email=None):
    """Resolve the canonical user_account.user_id for a single session per user."""
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        cursor.execute("SHOW COLUMNS FROM user_account")
        cols = {row['Field'] for row in cursor.fetchall()}

        login_identifier = (
            email or getattr(user, 'email', '') or getattr(user, 'username', '') or ''
        ).strip().lower()
        if login_identifier:
            where_clauses = []
            params = []
            if 'email' in cols:
                where_clauses.append("LOWER(email) = %s")
                params.append(login_identifier)
            if 'user_name' in cols:
                where_clauses.append("LOWER(user_name) = %s")
                params.append(login_identifier)
            if where_clauses:
                cursor.execute(
                    f"SELECT user_id FROM user_account WHERE {' OR '.join(where_clauses)} LIMIT 1",
                    tuple(params)
                )
                row = cursor.fetchone()
                if row:
                    return row['user_id']

        for cand in [
            getattr(user, 'account_id', None),
            getattr(user, 'user_id', None),
            getattr(user, 'id', None),
            getattr(user, 'master_id', None),
        ]:
            if cand is not None:
                cursor.execute(
                    "SELECT user_id FROM user_account WHERE user_id = %s LIMIT 1",
                    (cand,)
                )
                row = cursor.fetchone()
                if row:
                    return row['user_id']

        return None
    finally:
        cursor.close()
        conn.close()


def _set_active_device_session(account_user_id, device_id, client_ip):
    if not account_user_id:
        raise ValueError("Cannot set single-device session: account_user_id is None")
    token = uuid.uuid4().hex
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        _ensure_single_device_columns(cursor)
        cursor.execute(
            """
            UPDATE user_account
            SET active_login_token = %s,
                active_device_id = %s,
                active_login_ip = %s,
                last_login_at = NOW()
            WHERE user_id = %s
            """,
            (token, device_id, client_ip, account_user_id)
        )
        conn.commit()
        return token
    finally:
        cursor.close()
        conn.close()


def _clear_active_device_session(account_user_id=None, session_token=None):
    if not account_user_id and not session_token:
        return
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        _ensure_single_device_columns(cursor)
        if account_user_id:
            cursor.execute(
                """
                UPDATE user_account
                SET active_login_token = NULL,
                    active_device_id = NULL,
                    active_login_ip = NULL
                WHERE user_id = %s
                """,
                (account_user_id,)
            )
        elif session_token:
            cursor.execute(
                """
                UPDATE user_account
                SET active_login_token = NULL,
                    active_device_id = NULL,
                    active_login_ip = NULL
                WHERE active_login_token = %s
                """,
                (session_token,)
            )
        conn.commit()
    finally:
        cursor.close()
        conn.close()


def _has_other_active_session(account_user_id, incoming_device_id):
    """Returns True if another device holds a non-expired active session."""
    if not account_user_id:
        return False
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        _ensure_single_device_columns(cursor)
        cursor.execute(
            """
            SELECT active_login_token,
                   active_device_id,
                   TIMESTAMPDIFF(MINUTE, last_login_at, NOW()) AS idle_minutes
            FROM user_account
            WHERE user_id = %s
            LIMIT 1
            """,
            (account_user_id,)
        )
        row = cursor.fetchone()
        if not row:
            return False

        existing_token = (row.get('active_login_token') or '').strip()
        existing_device = (row.get('active_device_id') or '').strip()
        idle_minutes = row.get('idle_minutes')

        if not existing_token:
            return False

        # Auto-expire dead sessions after 30 minutes of inactivity
        if idle_minutes is not None and idle_minutes >= SESSION_TIMEOUT_MINUTES:
            cursor.execute(
                """
                UPDATE user_account
                SET active_login_token = NULL,
                    active_device_id = NULL,
                    active_login_ip = NULL
                WHERE user_id = %s
                """,
                (account_user_id,)
            )
            conn.commit()
            return False

        # Allow the same device to re-authenticate cleanly
        if existing_device and existing_device == incoming_device_id:
            return False

        return True
    finally:
        cursor.close()
        conn.close()


def verify_single_device_session(user_id, enforce_for_students_only=True):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)
    try:
        _ensure_single_device_columns(cursor)
        cursor.execute(
            """
            SELECT user_id,
                   role_id,
                   active_login_token,
                   active_device_id,
                   TIMESTAMPDIFF(MINUTE, last_login_at, NOW()) AS idle_minutes
            FROM user_account
            WHERE user_id = %s
            LIMIT 1
            """,
            (user_id,)
        )
        row = cursor.fetchone()
        if not row:
            return False, "Account not found."

        # Student role_id is 1 in AuthService.ROLE_MAPPING
        if enforce_for_students_only and int(row.get('role_id') or 0) != 1:
            return True, None

        stored_token = (row.get('active_login_token') or '').strip()
        stored_device = (row.get('active_device_id') or '').strip()
        idle_minutes = row.get('idle_minutes')

        if idle_minutes is not None and idle_minutes >= SESSION_TIMEOUT_MINUTES:
            cursor.execute(
                """
                UPDATE user_account
                SET active_login_token = NULL,
                    active_device_id = NULL,
                    active_login_ip = NULL
                WHERE user_id = %s
                """,
                (user_id,)
            )
            conn.commit()
            return False, "Your session expired due to inactivity. Please log in again."

        req_token = (
            request.headers.get('X-Session-Token')
            or session.get('login_token')
            or ''
        ).strip()
        req_device = (
            request.headers.get('X-Device-Id')
            or session.get('device_id')
            or ''
        ).strip()

        if not stored_token or not req_token or stored_token != req_token:
            return False, "Session expired or invalid. Please log in again."

        if stored_device and req_device and stored_device != req_device:
            return False, "This account is active on another device."

        # Touch last_login_at to keep active exam sessions alive
        cursor.execute(
            "UPDATE user_account SET last_login_at = NOW() WHERE user_id = %s",
            (user_id,)
        )
        conn.commit()
        return True, None
    finally:
        cursor.close()
        conn.close()


@auth_bp.route('/signup', methods=['POST', 'OPTIONS'])
def signup():
    if request.method == 'OPTIONS':
        return jsonify({'status': 'OK'}), 200

    data = request.get_json() or {}
    name = data.get('name')
    email = data.get('email')
    password = data.get('password')

    if not all([name, email, password]):
        return jsonify({"message": "Missing required fields"}), 400

    try:
        new_user_id = auth_service.register_user(name, email, password)
        return jsonify({
            "message": "User created successfully",
            "user_id": new_user_id
        }), 201
    except ValueError as e:
        return jsonify({"message": str(e)}), 409
    except Exception as e:
        print(f"Error during signup: {e}")
        return jsonify({"message": "An internal server error occurred"}), 500


@auth_bp.route('/login', methods=['POST'])
def login():
    data = request.get_json() or {}
    email = (data.get('email') or '').strip()
    password = data.get('password')
    device_id = (
        data.get('device_id')
        or request.headers.get('X-Device-Id')
        or ''
    ).strip()

    if not all([email, password]):
        return jsonify({"message": "Missing email or password"}), 400

    if not device_id:
        return jsonify({"message": "Device ID is required for single-device login"}), 400

    print(f"DEBUG: Login attempt for email: {email}")
    user = auth_service.authenticate_user(email, password)
    print(f"DEBUG: Auth service returned: {'user found' if user else 'no user / invalid credentials'}")

    if user:
        account_user_id = _resolve_account_user_id(user, email=email)
        master_id = getattr(user, 'master_id', None)
        user_id = master_id if master_id else account_user_id
        role = (getattr(user, 'role', 'student') or 'student').lower()

        # Single-Device Session (Force-Overwrite — Zero Lockouts):
        # Instead of blocking login with 403 when a stale token exists, overwrite
        # active_login_token and active_device_id with a fresh session token.
        # Because verify_single_device_session() checks this token on every request,
        # the previous device is automatically invalidated on its next API call.
        client_ip = _get_client_ip()
        login_token = _set_active_device_session(account_user_id, device_id, client_ip)

        session.clear()
        session['logged_in'] = True
        session['id'] = user_id
        session['account_user_id'] = account_user_id
        session['role'] = role
        session['username'] = user.username
        session['login_token'] = login_token
        session['device_id'] = device_id

        return jsonify({
            "message": "Login successful",
            "session_token": login_token,
            "device_id": device_id,
            "user": {
                "id": user_id,
                "name": user.username,
                "role": session['role']
            }
        }), 200
    else:
        return jsonify({"message": "Invalid credentials"}), 401


@auth_bp.route('/logout', methods=['POST'])
def logout():
    account_user_id = session.get('account_user_id') or session.get('id')
    req_token = (
        request.headers.get('X-Session-Token')
        or session.get('login_token')
        or ''
    ).strip()
    try:
        _clear_active_device_session(
            account_user_id=account_user_id,
            session_token=req_token or None
        )
    except Exception as e:
        print(f"Error clearing active session on logout: {e}")
    session.clear()
    return jsonify({"message": "Logout successful"}), 200


@auth_bp.route('/profile', methods=['GET'])
def get_profile():
    if session.get('logged_in'):
        user_id = session.get('account_user_id') or session.get('id')
        if not user_id:
            return jsonify({"message": "User ID not found in session."}), 401

        is_valid, reason = verify_single_device_session(
            user_id, enforce_for_students_only=True
        )
        if not is_valid:
            session.clear()
            return jsonify({"message": reason, "code": "SESSION_EXPIRED"}), 401

        user_details = auth_service.get_user_by_id(session.get('id') or user_id)
        if user_details:
            role = getattr(user_details, 'role', 'student')
            enrollment_no = None

            if role == 'student':
                conn = get_db_connection()
                cursor = conn.cursor(pymysql.cursors.DictCursor)
                try:
                    cursor.execute(
                        "SELECT enrollment_no FROM student WHERE id=%s",
                        (user_details.master_id,)
                    )
                    stu_record = cursor.fetchone()
                    if stu_record:
                        enrollment_no = stu_record.get('enrollment_no')
                finally:
                    cursor.close()
                    conn.close()

            return jsonify({
                "user_id": user_details.master_id,
                "username": user_details.username,
                "email": user_details.email,
                "enrollment_no": enrollment_no,
                "role": getattr(user_details, 'role', 'student'),
                "message": "User profile data retrieved."
            }), 200
        else:
            return jsonify({"message": "User not found"}), 404
    else:
        return jsonify({"message": "Unauthorized"}), 401