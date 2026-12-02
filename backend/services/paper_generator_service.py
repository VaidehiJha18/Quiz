import random
import pymysql
from backend.extensions import get_db_connection
from backend.services import semantic_service


def generate_exam_paper(teacher_id, blueprint):
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)

    try:
        course_id = blueprint['course_id']

        # =========================================================================
        # 1. PRE-CHECK: Does the course have ANY questions at all?
        # =========================================================================
        cursor.execute("""
            SELECT COUNT(*) AS total_count
            FROM question_bank qb
            JOIN question_course qc ON qb.id = qc.question_id
            WHERE qc.course_id = %s
        """, (course_id,))
        course_total = cursor.fetchone()

        if not course_total or course_total['total_count'] == 0:
            raise Exception(
                "Cannot generate paper: No questions exist in the Question Bank for this course. "
                "Please upload course questions first."
            )

        # =========================================================================
        # 2. INVENTORY AUDIT: Verify SUFFICIENT questions per mark weight
        # =========================================================================
        required_marks_counts = {}
        for q_block in blueprint.get('questions', []):
            for part in q_block.get('sub_parts', []):
                if part.get('mode', 'auto') == 'auto':
                    m = int(part.get('marks') or 1)
                    required_marks_counts[m] = required_marks_counts.get(m, 0) + 1

            for part in q_block.get('or_sub_parts', []):
                if part.get('mode', 'auto') == 'auto':
                    m = int(part.get('marks') or 1)
                    required_marks_counts[m] = required_marks_counts.get(m, 0) + 1

        # Check available pool for each required mark value
        for marks_val, needed_count in required_marks_counts.items():
            cursor.execute("""
                SELECT COUNT(*) AS available_count
                FROM question_bank qb
                JOIN question_course qc ON qb.id = qc.question_id
                WHERE qc.course_id = %s AND qb.marks = %s
            """, (course_id, marks_val))
            res = cursor.fetchone()
            avail = res['available_count'] if res else 0

            # HALT: Block generation if there are not enough questions
            if avail < needed_count:
                raise Exception(
                    f"Insufficient questions in Question Bank. Required: {needed_count} question(s) of "
                    f"{marks_val} Mark(s), but only {avail} found. Please add more questions to proceed."
                )

        # =========================================================================
        # 3. GENERATION ENGINE (Only runs when inventory is verified)
        # =========================================================================
        cursor.execute("""
            INSERT INTO generated_question_papers (teacher_id, course_id, paper_title, exam_type, total_marks, academic_year)
            VALUES (%s, %s, %s, %s, %s, %s)
        """, (
            teacher_id,
            course_id,
            blueprint['paper_title'],
            blueprint['exam_type'],
            blueprint['total_marks'],
            blueprint.get('academic_year', '2025-2026')
        ))
        paper_id = cursor.lastrowid
        selected_question_ids = []
        selected_vectors = []

        for sec_order, q_block in enumerate(blueprint.get('questions', []), start=1):
            cursor.execute("""
                INSERT INTO paper_sections (paper_id, question_number, section_order, instructions, total_section_marks)
                VALUES (%s, %s, %s, %s, %s)
            """, (
                paper_id,
                q_block.get('question_number', f'Q.{sec_order}'),
                sec_order,
                q_block.get('instructions', 'Attempt all questions.'),
                q_block.get('total_section_marks', 5)
            ))
            section_id = cursor.lastrowid

            def process_sub_parts(part_list, is_or=False):
                for display_order, part in enumerate(part_list, start=1):
                    mode = part.get('mode', 'auto')
                    chosen_qid = None
                    chosen_vec = None
                    target_marks = int(part.get('marks') or 1)
                    target_type = part.get('type') or 'Descriptive'
                    units = part.get('units', [])

                    if mode == 'manual' and part.get('manual_text'):
                        # A. Insert master question into question_bank
                        cursor.execute("""
                            INSERT INTO question_bank (question_txt, marks, question_type, unit, bloom_level, course_outcome)
                            VALUES (%s, %s, %s, %s, %s, %s)
                        """, (
                            part['manual_text'],
                            target_marks,
                            target_type,
                            units[0] if units else '1',
                            'Understand',
                            'CO1'
                        ))
                        chosen_qid = cursor.lastrowid
                        chosen_vec = semantic_service.get_or_compute_embedding(
                            cursor, chosen_qid, part['manual_text'], None
                        )

                        # B. Link to Course
                        cursor.execute(
                            "INSERT INTO question_course (question_id, course_id) VALUES (%s, %s)",
                            (chosen_qid, blueprint['course_id'])
                        )

                        # C. Link to Creator Teacher so it shows under "My Questions"
                        cursor.execute("""
                            INSERT INTO question_employee (question_id, employee_id)
                            VALUES (%s, %s)
                            ON DUPLICATE KEY UPDATE employee_id = VALUES(employee_id)
                        """, (chosen_qid, teacher_id))

                    elif mode == 'bank' and part.get('selected_qid'):
                        chosen_qid = int(part['selected_qid'])
                        cursor.execute(
                            "SELECT question_txt, semantic_vector FROM question_bank WHERE id = %s",
                            (chosen_qid,)
                        )
                        row = cursor.fetchone()
                        if row:
                            chosen_vec = semantic_service.get_or_compute_embedding(
                                cursor, chosen_qid, row['question_txt'], row.get('semantic_vector')
                            )

                    else:
                        query = """
                            SELECT qb.id, qb.question_txt, qb.semantic_vector
                            FROM question_bank qb
                            JOIN question_course qc ON qb.id = qc.question_id
                            WHERE qc.course_id = %s AND qb.marks = %s
                        """
                        params = [course_id, target_marks]
                        if units:
                            placeholders = ','.join(['%s'] * len(units))
                            query += f" AND qb.unit IN ({placeholders})"
                            params.extend(units)

                        cursor.execute(query, tuple(params))
                        rows = cursor.fetchall()
                        available = [r for r in rows if r['id'] not in selected_question_ids]

                        # Fallback to course marks without unit restriction if needed
                        if not available:
                            cursor.execute("""
                                SELECT qb.id, qb.question_txt, qb.semantic_vector
                                FROM question_bank qb
                                JOIN question_course qc ON qb.id = qc.question_id
                                WHERE qc.course_id = %s AND qb.marks = %s
                            """, (course_id, target_marks))
                            fallback_rows = cursor.fetchall()
                            available = [r for r in fallback_rows if r['id'] not in selected_question_ids]

                        if not available:
                            raise Exception(
                                f"Insufficient distinct {target_marks}-Mark questions for {q_block.get('question_number')} "
                                f"sub-part {part.get('sub_label')}. Please add more questions to proceed."
                            )

                        # Semantic Deduplication: shuffle and pick the first non-duplicate candidate
                        random.shuffle(available)
                        for cand in available:
                            vec = semantic_service.get_or_compute_embedding(
                                cursor, cand['id'], cand['question_txt'], cand.get('semantic_vector')
                            )
                            is_dup, matched_id, score = semantic_service.is_semantic_duplicate(
                                vec, selected_vectors, threshold=0.80
                            )
                            if is_dup:
                                print(f"[SemanticDedup - Paper] Skipped Q#{cand['id']} (similarity {score:.2f} with Q#{matched_id})")
                                continue

                            chosen_qid = cand['id']
                            chosen_vec = vec
                            break

                        # Graceful fallback if every remaining candidate was semantically similar
                        if chosen_qid is None:
                            fallback_pick = available[0]
                            chosen_qid = fallback_pick['id']
                            chosen_vec = semantic_service.get_or_compute_embedding(
                                cursor, chosen_qid, fallback_pick['question_txt'], fallback_pick.get('semantic_vector')
                            )
                            print(f"[SemanticDedup - Paper] Warning: Pool exhausted, fell back to Q#{chosen_qid}")

                    selected_question_ids.append(chosen_qid)
                    if chosen_vec:
                        selected_vectors.append({"id": chosen_qid, "vector": chosen_vec})

                    cursor.execute("""
                        INSERT INTO paper_question_items 
                        (paper_id, section_id, question_id, sub_label, is_or_choice, marks, display_order)
                        VALUES (%s, %s, %s, %s, %s, %s, %s)
                    """, (paper_id, section_id, chosen_qid, part.get('sub_label', 'a.'), is_or, target_marks, display_order))

            process_sub_parts(q_block.get('sub_parts', []), is_or=False)
            if q_block.get('or_sub_parts'):
                process_sub_parts(q_block['or_sub_parts'], is_or=True)

        for qid in selected_question_ids:
            cursor.execute("""
                INSERT INTO exam_question_usage_history (question_id, paper_id, academic_year, exam_type)
                VALUES (%s, %s, %s, %s)
            """, (qid, paper_id, blueprint.get('academic_year', '2025-2026'), blueprint['exam_type']))

        conn.commit()
        return {"status": "success", "paper_id": paper_id}
    except Exception as e:
        conn.rollback()
        raise e
    finally:
        cursor.close()
        conn.close()


def get_paper_full_details(paper_id):
    """
    Retrieves full nested structure of a generated question paper for preview and export.
    """
    conn = get_db_connection()
    cursor = conn.cursor(pymysql.cursors.DictCursor)

    try:
        cursor.execute("""
            SELECT p.*, c.course_name 
            FROM generated_question_papers p
            JOIN course c ON p.course_id = c.id
            WHERE p.id = %s
        """, (paper_id,))
        paper = cursor.fetchone()
        if not paper:
            return None

        # Fetch sections
        cursor.execute("""
            SELECT * FROM paper_sections WHERE paper_id = %s ORDER BY section_order ASC
        """, (paper_id,))
        sections = cursor.fetchall()

        # Fetch all questions mapped to sections
        cursor.execute("""
            SELECT pqi.*, qb.question_txt, qb.bloom_level, qb.course_outcome, qb.diagram_url, qb.question_type
            FROM paper_question_items pqi
            JOIN question_bank qb ON pqi.question_id = qb.id
            WHERE pqi.paper_id = %s
            ORDER BY pqi.section_id, pqi.is_or_choice ASC, pqi.display_order ASC
        """, (paper_id,))
        items = cursor.fetchall()

        # Attach items to sections
        for sec in sections:
            sec['main_questions'] = [it for it in items if it['section_id'] == sec['id'] and not it['is_or_choice']]
            sec['or_questions'] = [it for it in items if it['section_id'] == sec['id'] and it['is_or_choice']]

        paper['sections'] = sections
        return paper
    finally:
        cursor.close()
        conn.close()