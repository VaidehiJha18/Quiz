import hashlib
import json
import re
import numpy as np

VECTOR_DIM = 384


def _tokenize(text: str) -> list:
    cleaned = re.sub(r"[^a-z0-9\s]", " ", text.lower())
    words = [w for w in cleaned.split() if len(w) > 1]
    tokens = list(words)
    # Add word bigrams for phrase-level semantic overlap
    tokens.extend(f"{words[i]}_{words[i + 1]}" for i in range(len(words) - 1))
    return tokens


def compute_embedding(text: str) -> list:
    """Converts raw question text into a 384-dimensional normalized vector without PyTorch."""
    if not text or not text.strip():
        return []

    tokens = _tokenize(text)
    if not tokens:
        return []

    vec = np.zeros(VECTOR_DIM, dtype=np.float32)
    for tok in tokens:
        digest = hashlib.blake2b(tok.encode("utf-8"), digest_size=8).digest()
        val = int.from_bytes(digest, "little")
        idx = val % VECTOR_DIM
        sign = 1.0 if ((val >> 32) & 1) == 0 else -1.0
        vec[idx] += sign

    norm = np.linalg.norm(vec)
    if norm > 0:
        vec = vec / norm
    return vec.tolist()


def parse_cached_vector(raw_vec):
    """Safely parses a JSON vector stored in MySQL."""
    if not raw_vec:
        return None
    if isinstance(raw_vec, (list, tuple)):
        return raw_vec
    try:
        return json.loads(raw_vec)
    except Exception:
        return None


def get_or_compute_embedding(cursor, question_id: int, question_txt: str, cached_vec=None) -> list:
    """
    Returns cached embedding if present; otherwise computes a lightweight normalized vector
    and caches it in question_bank.semantic_vector for future generations.
    """
    vec = parse_cached_vector(cached_vec)
    if vec and len(vec) == VECTOR_DIM:
        return vec

    vec = compute_embedding(question_txt)
    if vec and question_id:
        try:
            cursor.execute(
                "UPDATE question_bank SET semantic_vector = %s WHERE id = %s",
                (json.dumps(vec), question_id)
            )
        except Exception as e:
            print(f"[SemanticService] Warning: Failed to cache vector for Q#{question_id}: {e}")
    return vec


def cosine_similarity(vec_a: list, vec_b: list) -> float:
    """Computes cosine similarity between two embeddings (0.0 to 1.0)."""
    if not vec_a or not vec_b:
        return 0.0
    a = np.asarray(vec_a, dtype=np.float32)
    b = np.asarray(vec_b, dtype=np.float32)
    if a.shape != b.shape:
        return 0.0
    denom = np.linalg.norm(a) * np.linalg.norm(b)
    if denom == 0:
        return 0.0
    return float(np.dot(a, b) / denom)


def is_semantic_duplicate(candidate_vec: list, selected_items: list, threshold: float = 0.80):
    """
    Checks candidate_vec against already-selected items:
    selected_items = [{'id': int, 'vector': list}, ...]
    Returns (is_dup: bool, matched_id: int | None, score: float)
    """
    best_score = 0.0
    matched_id = None

    for item in selected_items:
        score = cosine_similarity(candidate_vec, item["vector"])
        if score > best_score:
            best_score = score
            matched_id = item["id"]

    if best_score >= threshold:
        return True, matched_id, best_score
    return False, None, best_score