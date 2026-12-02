// // import React, { useEffect, useState } from 'react';
// // import { useParams } from 'react-router-dom';
// // import axios from 'axios';
// // import './QuizResult.css'; // You'll create this CSS next


// // const QuizResult = () => {
// //   const { attemptId } = useParams();
// //   const [result, setResult] = useState(null);

// //   useEffect(() => {
// //     const fetchResult = async () => {
// //       try {
// //         // Ensure you import 'api' from your apiService or use axios directly with credentials
// //         const res = await axios.get(`http://localhost:5000/student/result/${attemptId}`, { withCredentials: true });
// //         setResult(res.data);
// //       } catch (err) {
// //         console.error("Error loading result", err);
// //       }
// //     };
// //     fetchResult();
// //   }, [attemptId]);

// //   if (!result) return <div>Loading Results...</div>;

// //   return (
// //     <div className="result-container">
// //       <div className="result-header">
// //         <h1>{result.meta.quiz_title} - Results</h1>
// //         <div className="score-card">
// //           <h2>Score: {result.meta.total_score}</h2>
// //         </div>
// //       </div>

// //       <div className="questions-review">
// //         {result.questions.map((q, index) => (
// //           <div key={index} className="review-card">
// //             <h3>Q{index + 1}: {q.question_txt}</h3>
// //             <div className="options-list">
// //               {q.options.map((opt) => (
// //                 <div 
// //                   key={opt.id} 
// //                   className={`review-option ${opt.status}`}
// //                 >
// //                   {opt.text}
// //                   {/* Status Icons */}
// //                   {opt.status === 'correct' && <span className="icon">✅ (Your Answer)</span>}
// //                   {opt.status === 'wrong' && <span className="icon">❌ (Your Answer)</span>}
// //                   {opt.status === 'missed' && <span className="icon">⬅ Correct Answer</span>}
// //                 </div>
// //               ))}
// //             </div>
// //             <div className="marks-badge">Marks: {q.marks_awarded} / {q.marks}</div>
// //           </div>
// //         ))}
// //       </div>
// //     </div>
// //   );
// // };

// // export default QuizResult;

// import React, { useEffect, useState, useMemo } from 'react';
// import { useParams } from 'react-router-dom';
// import { api } from '../api/apiService';
// import './QuizResult.css';

// const QuizResult = () => {
//   const { attemptId } = useParams();
//   const [result, setResult] = useState(null);
//   const [error, setError] = useState('');

//   useEffect(() => {
//     const fetchResult = async () => {
//       try {
//         const res = await api.get(`/student/result/${attemptId}`);
//         setResult(res.data);
//       } catch (err) {
//         console.error("Error loading result", err);
//         setError(err.response?.data?.message || "Unable to load result.");
//       }
//     };
//     fetchResult();
//   }, [attemptId]);

//   const weakAreas = useMemo(() => {
//     if (!result?.questions) return [];
//     const bucketMap = {};

//     result.questions.forEach((q) => {
//       const topic = q.topic || q.unit_name || q.unit || q.question_type || 'General Concepts';
//       const maxMarks = Number(q.marks || 0);
//       const earned = Number(q.marks_awarded || 0);

//       if (!bucketMap[topic]) {
//         bucketMap[topic] = { topic, earned: 0, total: 0, missedCount: 0 };
//       }
//       bucketMap[topic].earned += earned;
//       bucketMap[topic].total += maxMarks;
//       if (earned < maxMarks) {
//         bucketMap[topic].missedCount += 1;
//       }
//     });

//     return Object.values(bucketMap)
//       .map((item) => ({
//         ...item,
//         accuracy: item.total > 0 ? Math.round((item.earned / item.total) * 100) : 0
//       }))
//       .filter((item) => item.accuracy < 70 || item.missedCount > 0)
//       .sort((a, b) => a.accuracy - b.accuracy);
//   }, [result]);

//   if (error) return <div className="result-error">{error}</div>;
//   if (!result) return <div>Loading Results...</div>;

//   return (
//     <div className="result-container">
//       <div className="result-header">
//         <h1>{result.meta.quiz_title} - Results</h1>
//         <div className="score-card">
//           <h2>Score: {result.meta.total_score}</h2>
//         </div>
//       </div>

//       {/* Weak-Area Insights Panel */}
//       <div className="weak-areas-section">
//         <h3>Areas for Improvement</h3>
//         {weakAreas.length === 0 ? (
//           <p>Great job! Strong performance across all covered areas.</p>
//         ) : (
//           <ul>
//             {weakAreas.map((area) => (
//               <li key={area.topic}>
//                 <strong>{area.topic}</strong> — {area.accuracy}% accuracy ({area.earned}/{area.total} marks, {area.missedCount} incomplete/incorrect)
//               </li>
//             ))}
//           </ul>
//         )}
//       </div>

//       <div className="questions-review">
//         {result.questions.map((q, index) => (
//           <div key={q.id || index} className="review-card">
//             <h3>Q{index + 1}: {q.question_txt}</h3>
//             <div className="options-list">
//               {q.options.map((opt) => (
//                 <div
//                   key={opt.id}
//                   className={`review-option ${opt.status}`}
//                 >
//                   {opt.text}
//                   {opt.status === 'correct' && <span className="icon">✅ (Your Answer)</span>}
//                   {opt.status === 'wrong' && <span className="icon">❌ (Your Answer)</span>}
//                   {opt.status === 'missed' && <span className="icon">⬅ Correct Answer</span>}
//                 </div>
//               ))}
//             </div>
//             <div className="marks-badge">Marks: {q.marks_awarded} / {q.marks}</div>
//           </div>
//         ))}
//       </div>
//     </div>
//   );
// };

// export default QuizResult;
import React, { useEffect, useState, useMemo } from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { api } from '../api/apiService';
import './QuizResult.css';

const QuizResult = () => {
  const { attemptId } = useParams();
  const navigate = useNavigate();
  const [result, setResult] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  useEffect(() => {
    const fetchResult = async () => {
      setLoading(true);
      setError('');
      try {
        const res = await api.get(`/student/result/${attemptId}`);
        setResult(res.data);
      } catch (err) {
        console.error('Error loading result', err);
        setError(err.response?.data?.message || 'Unable to load result.');
      } finally {
        setLoading(false);
      }
    };
    fetchResult();
  }, [attemptId]);

  const weakAreas = useMemo(() => {
    if (Array.isArray(result?.weak_areas)) {
      return result.weak_areas;
    }
    if (!Array.isArray(result?.questions)) {
      return [];
    }

    const bucketMap = {};
    result.questions.forEach((q) => {
      const unitVal = q.unit !== undefined && q.unit !== null ? `Unit ${q.unit}` : 'General Topic';
      const topic = q.unit_title ? `${unitVal} - ${q.unit_title}` : unitVal;
      const maxMarks = Number(q.marks || 0);
      const earned = Number(q.marks_awarded || 0);

      if (!bucketMap[topic]) {
        bucketMap[topic] = {
          topic,
          topics_covered: q.unit_topics || '',
          earned_marks: 0,
          total_marks: 0,
          questions_count: 0,
          weak_questions_count: 0
        };
      }

      bucketMap[topic].earned_marks += earned;
      bucketMap[topic].total_marks += maxMarks;
      bucketMap[topic].questions_count += 1;
      if (earned < maxMarks) {
        bucketMap[topic].weak_questions_count += 1;
      }
    });

    return Object.values(bucketMap)
      .map((item) => ({
        ...item,
        accuracy: item.total_marks > 0 ? Math.round((item.earned_marks / item.total_marks) * 100) : 0
      }))
      .filter((item) => item.accuracy < 70 || item.weak_questions_count > 0)
      .sort((a, b) => a.accuracy - b.accuracy);
  }, [result]);

  if (loading) return <div className="result-container">Loading Results...</div>;
  if (error) {
    return (
      <div className="result-container">
        <div className="result-error">{error}</div>
        <button type="button" onClick={() => navigate(-1)} style={{ marginTop: '12px' }}>
          Go Back
        </button>
      </div>
    );
  }
  if (!result) return null;

  return (
    <div className="result-container">
      <div className="result-header">
        <div>
          <button type="button" onClick={() => navigate(-1)} style={{ marginBottom: '10px', cursor: 'pointer' }}>
            ← Back
          </button>
          <h1>{result.meta?.quiz_title || 'Quiz'} - Results</h1>
        </div>
        <div className="score-card">
          <h2>Score: {result.meta?.total_score ?? 0}</h2>
        </div>
      </div>

      {/* Weak-Area Insights Section */}
      <div
        className="weak-areas-section"
        style={{
          backgroundColor: '#fff7ed',
          border: '1px solid #fed7aa',
          borderRadius: '12px',
          padding: '18px 22px',
          marginBottom: '24px'
        }}
      >
        <h3 style={{ marginTop: 0, color: '#9a3412' }}>Weak-Area Insights & Topics to Review</h3>
        {weakAreas.length === 0 ? (
          <p style={{ margin: 0, color: '#166534' }}>
            Strong performance across all covered units/topics on this quiz!
          </p>
        ) : (
          <div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
            {weakAreas.map((area) => (
              <div
                key={area.topic}
                style={{
                  backgroundColor: '#ffffff',
                  border: '1px solid #ffedd5',
                  borderRadius: '8px',
                  padding: '12px 14px'
                }}
              >
                <div style={{ fontWeight: 700, color: '#1e293b' }}>
                  {area.topic} — {area.accuracy}% accuracy ({area.earned_marks}/{area.total_marks} marks)
                </div>
                <div style={{ fontSize: '0.88rem', color: '#64748b', marginTop: '4px' }}>
                  {area.weak_questions_count} of {area.questions_count} question(s) missed or partially scored
                  {area.topics_covered ? ` • Syllabus topics: ${area.topics_covered}` : ''}
                </div>
              </div>
            ))}
          </div>
        )}
      </div>

      <div className="questions-review">
        {(result.questions || []).map((q, index) => (
          <div key={q.question_id || index} className="review-card">
            <h3>
              Q{index + 1}: {q.question_txt}
            </h3>
            {q.unit && (
              <p style={{ fontSize: '0.85rem', color: '#64748b', marginTop: '4px' }}>
                {q.unit_title ? `Unit ${q.unit} (${q.unit_title})` : `Unit ${q.unit}`}
              </p>
            )}
            <div className="options-list">
              {(q.options || []).map((opt) => (
                <div key={opt.id} className={`review-option ${opt.status}`}>
                  {opt.text}
                  {opt.status === 'correct' && <span className="icon">✅ (Your Answer)</span>}
                  {opt.status === 'wrong' && <span className="icon">❌ (Your Answer)</span>}
                  {opt.status === 'missed' && <span className="icon">⬅ Correct Answer</span>}
                </div>
              ))}
            </div>
            <div className="marks-badge">
              Marks: {q.marks_awarded} / {q.marks}
            </div>
          </div>
        ))}
      </div>
    </div>
  );
};

export default QuizResult;