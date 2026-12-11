import { useState, useEffect, useRef, useCallback } from 'react';
import axios from 'axios';

const WINDOW_BATCH_THRESHOLD = 3; // Auto-flush immediately after 3 unsaved clicks
const SYNC_INTERVAL_MS = 5000;    // Background flush every 5 seconds

export default function useSlidingWindowSync(quizToken, isQuizStarted) {
  const storageKey = `quiz_draft_${quizToken}`;

  // 1. Optimistic UI State (restored from localStorage if available)
  const [answers, setAnswers] = useState(() => {
    try {
      const cached = localStorage.getItem(storageKey);
      return cached ? JSON.parse(cached) : {};
    } catch {
      return {};
    }
  });

  // Sync status badge: 'idle' | 'syncing' | 'saved' | 'offline'
  const [syncStatus, setSyncStatus] = useState('idle');
  const [pendingCount, setPendingCount] = useState(0);

  // Sliding Window Queue: { [questionId]: selectedOptionId }
  const pendingWindowRef = useRef({});
  const isFlushingRef = useRef(false);

  // Merge server-side drafts (if student refreshed or reopened)
  const hydrateFromServer = useCallback((serverSavedAnswers = {}) => {
    setAnswers((prev) => {
      const merged = { ...serverSavedAnswers, ...prev };
      try {
        localStorage.setItem(storageKey, JSON.stringify(merged));
      } catch {}
      return merged;
    });
  }, [storageKey]);

  // 2. Background Flush (Transaction Later + ACK Slide)
  const flushWindow = useCallback(async () => {
    if (!quizToken || isFlushingRef.current) return;

    const entries = Object.entries(pendingWindowRef.current);
    if (entries.length === 0) return;

    // Snapshot the current window to send in-flight
    const batch = entries.map(([qId, optId]) => ({
      question_id: Number(qId),
      selected_option_id: Number(optId),
    }));

    isFlushingRef.current = true;
    setSyncStatus('syncing');

    try {
      const res = await axios.post('/student/sync-answers', {
        token: quizToken,
        answers: batch,
      });

      const ackedIds = res.data?.synced_question_ids || [];

      // Slide the window: remove only ACKed items (unless user changed that question again while in-flight)
      batch.forEach(({ question_id, selected_option_id }) => {
        if (
          ackedIds.includes(question_id) &&
          pendingWindowRef.current[question_id] === selected_option_id
        ) {
          delete pendingWindowRef.current[question_id];
        }
      });

      const remaining = Object.keys(pendingWindowRef.current).length;
      setPendingCount(remaining);
      setSyncStatus(remaining === 0 ? 'saved' : 'syncing');
    } catch (err) {
      // Network offline or server timeout: keep items in window to retry next cycle
      console.warn('Sliding window sync delayed (will retry):', err.message);
      setSyncStatus('offline');
    } finally {
      isFlushingRef.current = false;
    }
  }, [quizToken]);

  // 3. Optimistic Answer Selection (0ms UI Update)
  const selectAnswer = useCallback((questionId, optionId) => {
    // Step A: Instant UI update + localStorage backup
    setAnswers((prev) => {
      const updated = { ...prev, [questionId]: optionId };
      try {
        localStorage.setItem(storageKey, JSON.stringify(updated));
      } catch {}
      return updated;
    });

    // Step B: Add to Sliding Window
    pendingWindowRef.current[questionId] = optionId;
    const count = Object.keys(pendingWindowRef.current).length;
    setPendingCount(count);

    // Step C: If window hits threshold, trigger background sync immediately
    if (count >= WINDOW_BATCH_THRESHOLD) {
      flushWindow();
    }
  }, [storageKey, flushWindow]);

  // 4. Periodic Background Sync + Online Recovery Listener
  useEffect(() => {
    if (!isQuizStarted) return;

    const timer = setInterval(() => {
      flushWindow();
    }, SYNC_INTERVAL_MS);

    const handleOnline = () => {
      flushWindow();
    };
    window.addEventListener('online', handleOnline);

    return () => {
      clearInterval(timer);
      window.removeEventListener('online', handleOnline);
    };
  }, [isQuizStarted, flushWindow]);

  // 5. Clear localStorage after final submit succeeds
  const clearLocalDraft = useCallback(() => {
    pendingWindowRef.current = {};
    setPendingCount(0);
    try {
      localStorage.removeItem(storageKey);
    } catch {}
  }, [storageKey]);

  return {
    answers,
    selectAnswer,
    hydrateFromServer,
    flushWindow,
    clearLocalDraft,
    syncStatus,
    pendingCount,
  };
}