import React, { useEffect, useState } from 'react';
import { 
  fetchSchools, fetchPrograms, fetchDepartments, fetchCourses, fetchCourseStats, 
  api 
} from '../api/apiService'; 
import Button from '../components/forms/Button';
import Dropdown from '../components/layout/Dropdown';
import { useNavigate } from 'react-router-dom';

export default function GenerateQuizPage() {
  const navigate = useNavigate();

  // --- STATE FOR SELECTIONS ---
  const [selections, setSelections] = useState({
    school: '',
    program: '',
    department: '',
    semester: '',
    course: ''
  });

  // --- STATE FOR DATA LISTS ---
  const [lists, setLists] = useState({
    schools: [],
    programs: [],
    departments: [],
    semesters: [1, 2, 3, 4, 5, 6, 7, 8],
    courses: []
  });

  const [assignedCourses, setAssignedCourses] = useState([]);

  // --- STATE FOR UNITS ---
  const [selectedUnits, setSelectedUnits] = useState([]);
  const availableUnits = [1, 2, 3, 4, 5];

  const [generatedLink, setGeneratedLink] = useState('');
  const [loading, setLoading] = useState(false);
  const [courseStats, setCourseStats] = useState(null);

  const [numQuestions, setNumQuestions] = useState(10);

  // 1. Auto-populate School, Program, and Department on Mount
  useEffect(() => {
    initializeProfessorMappings();
  }, []);

  const initializeProfessorMappings = async () => {
    try {
      const [schoolsRes, mapRes] = await Promise.all([
        fetchSchools(),
        api.get('/prof/assigned-mappings')
      ]);

      const schoolsList = schoolsRes.data || [];
      const { school_id, dept_id, assigned_courses } = mapRes.data || {};
      setAssignedCourses(assigned_courses || []);

      if (!school_id) {
        setLists(prev => ({ ...prev, schools: schoolsList }));
        return;
      }

      const progRes = await fetchPrograms(school_id);
      const programsList = progRes.data || [];

      let matchedProgramId = '';
      let departmentsList = [];

      for (const prog of programsList) {
        const deptRes = await fetchDepartments(prog.id);
        const depts = deptRes.data || [];
        if (depts.some(d => String(d.id) === String(dept_id))) {
          matchedProgramId = String(prog.id);
          departmentsList = depts;
          break;
        }
      }

      if (!matchedProgramId && programsList.length > 0) {
        matchedProgramId = String(programsList[0].id);
        const deptRes = await fetchDepartments(matchedProgramId);
        departmentsList = deptRes.data || [];
      }

      setLists(prev => ({
        ...prev,
        schools: schoolsList,
        programs: programsList,
        departments: departmentsList
      }));

      setSelections(prev => ({
        ...prev,
        school: String(school_id),
        program: matchedProgramId,
        department: dept_id ? String(dept_id) : ''
      }));
    } catch (err) {
      console.error("Error auto-populating mappings:", err);
      try {
        const res = await fetchSchools();
        setLists(prev => ({ ...prev, schools: res.data || [] }));
      } catch (fallbackErr) {
        console.error("Error loading School:", fallbackErr);
      }
    }
  };

  // --- HANDLERS ---
  const handleSchoolChange = async (e) => {
    const schoolId = e.target.value;
    setSelections({ ...selections, school: schoolId, program: '', department: '', semester: '', course: '' });
    setLists(prev => ({ ...prev, programs: [], departments: [], courses: [] })); 

    if (schoolId) {
      const res = await fetchPrograms(schoolId);
      setLists(prev => ({ ...prev, programs: res.data || [] }));
    }
  };

  const handleProgramChange = async (e) => {
    const programId = e.target.value;
    setSelections({ ...selections, program: programId, department: '', semester: '', course: '' });
    setLists(prev => ({ ...prev, departments: [], courses: [] }));

    if (programId) {
      const res = await fetchDepartments(programId);
      setLists(prev => ({ ...prev, departments: res.data || [] }));
    }
  };

  const handleDeptChange = (e) => {
    setSelections({ ...selections, department: e.target.value, semester: '', course: '' });
    setLists(prev => ({ ...prev, courses: [] }));
  };

  const handleSemesterChange = async (e) => {
    const sem = e.target.value;
    setSelections(prev => ({ ...prev, semester: sem, course: '' }));
    setSelectedUnits([]);
    setCourseStats(null);

    if (!sem) {
      setLists(prev => ({ ...prev, courses: [] }));
      return;
    }

    const matchedAssigned = assignedCourses.filter(
      c => String(c.semester_id) === String(sem)
    );

    if (matchedAssigned.length > 0) {
      setLists(prev => ({ ...prev, courses: matchedAssigned }));

      if (matchedAssigned.length === 1) {
        const autoCourseId = String(matchedAssigned[0].id);
        setSelections(prev => ({ ...prev, semester: sem, course: autoCourseId }));
        try {
          const statsRes = await fetchCourseStats(autoCourseId);
          setCourseStats(statsRes.data || null);
        } catch (err) {
          console.error('Failed to fetch course stats:', err);
        }
      }
    } else if (selections.department) {
      const res = await fetchCourses(selections.department, sem);
      setLists(prev => ({ ...prev, courses: res.data || [] }));
    }
  };

  const handleCourseChange = async (e) => {
    const course = e.target.value;
    setSelections({ ...selections, course });
    setSelectedUnits([]);

    if (!course) {
      setCourseStats(null);
      return;
    }

    try {
      const statsRes = await fetchCourseStats(course);
      setCourseStats(statsRes.data || null);
    } catch (err) {
      console.error('Failed to fetch course stats:', err);
      setCourseStats(null);
    }
  };

  // --- UNIT TOGGLE HANDLER ---
  const handleUnitToggle = (unitNumber) => {
    setSelectedUnits(prev => 
      prev.includes(unitNumber) 
        ? prev.filter(u => u !== unitNumber) 
        : [...prev, unitNumber]
    );
  };

  // --- GENERATE QUIZ LOGIC ---
  const handleGenerateQuiz = async () => {
    if (!selections.course) {
      alert("Please select a course first.");
      return;
    }
    setLoading(true);
    try {
      const res = await api.post('/prof/generate', { 
        course_id: selections.course, 
        units: selectedUnits,
        num_questions: Number(numQuestions) 
      });

      if (res.status === 201) {
        setGeneratedLink(res.data.quiz_link);
        const usedTeacher = res.data.used_teacher_filter;
        const count = res.data.question_count || 0;
        if (usedTeacher === false) {
          alert(`Quiz generated using course pool with ${count} questions (no teacher-specific questions found).`);
        } else {
          alert(`Quiz generated and saved successfully with ${count} questions.`);
        }
        navigate('/professor/quizzes'); //pri
      }
    } catch (error) {
      if (error.response && error.response.status === 403) {
        alert("Session expired. Please log in again.");
      } else {
        console.error("Generation failed:", error);
        alert("Failed to generate quiz. Ensure questions exist for this course and selected units.");
      }
    } finally {
      setLoading(false);
    }
  };

  const filterHandlers = {
    handleSchoolChange,
    handleDeptChange,
    handleProgramChange,
    handleSemesterChange,
    handleCourseChange
  };

  return (
    <main className="main-content" style={styles.mainContainer}>
      
      <h2 style={styles.pageTitle}>Generate Quiz Form</h2>

      {generatedLink && (
        <div style={styles.successCard}>
          <h3>Generated Quiz Link:</h3>
          <a href={generatedLink} target="_blank" rel="noreferrer" style={styles.link}>
            {generatedLink}
          </a>
          <p style={{marginTop: '10px', color: 'green', fontWeight: 'bold'}}>Status: Link Generated</p>
        </div>
      )}

      <div style={styles.card}>
        <Dropdown
          lists={lists} 
          selections={selections}
          handlers={filterHandlers}
        />

        {courseStats && (
          <div style={{ marginTop: '16px', textAlign: 'center', color: '#333' }}>
            <strong>Course Questions:</strong> {courseStats.total_for_course || 0} • <strong>Your Questions:</strong> {courseStats.teacher_for_course || 0}
          </div>
        )}

        {selections.course && (
          <div style={{ margin: '20px 0', padding: '15px', backgroundColor: 'rgba(255,255,255,0.4)', borderRadius: '8px' }}>
            <p style={{ fontWeight: 'bold', marginBottom: '10px', color: '#333' }}>Select Units to Include (Leave blank for full syllabus):</p>
            <div style={{ display: 'flex', gap: '15px', flexWrap: 'wrap' }}>
              {availableUnits.map(unit => (
                <label key={unit} style={{ cursor: 'pointer', display: 'flex', alignItems: 'center', color: '#333', fontWeight: '500' }}>
                  <input 
                    type="checkbox" 
                    checked={selectedUnits.includes(unit)} 
                    onChange={() => handleUnitToggle(unit)} 
                    style={{ marginRight: '8px', cursor: 'pointer' }}
                  />
                  Unit {unit}
                </label>
              ))}
            </div>
          </div>
        )}

        {selections.course && (
          <div className="form-group" style={{ marginTop: '20px', marginBottom: '10px', textAlign: 'left' }}>
            <label style={{ fontWeight: '600', marginBottom: '8px', display: 'block', color: '#333' }}>
              Number of Questions:
            </label>
            <select 
              value={numQuestions} 
              onChange={(e) => setNumQuestions(e.target.value)}
              style={{ 
                padding: '10px 12px', 
                borderRadius: '6px', 
                border: '1px solid #ccc', 
                width: '200px',
                fontSize: '1rem',
                backgroundColor: '#fff',
                cursor: 'pointer'
              }}
            >
              <option value={5}>5 Questions</option>
              <option value={10}>10 Questions</option>
              <option value={15}>15 Questions</option>
              <option value={20}>20 Questions</option>
              <option value={30}>30 Questions</option>
              <option value={50}>50 Questions</option>
            </select>
          </div>
        )}

        <div style={{marginTop: '30px', textAlign: 'center'}}>
          <Button 
            label={loading ? "Generating..." : "Generate Quiz"} 
            onClick={handleGenerateQuiz} 
            className="btn btn-primary"
            style={{width: '200px', fontSize: '1.1rem'}}
            disabled={!selections.course || loading}
          />
        </div>

      </div>
    </main>
  );
}

// --- CSS STYLES ---
const styles = {
  mainContainer: {
    padding: '40px',
    maxWidth: '1000px',
    margin: '0 auto',
    boxSizing: 'border-box'
  },
  pageTitle: {
    textAlign: 'center',
    color: '#333',
    marginBottom: '30px',
    fontSize: '2rem',
    fontWeight: 'bold'
  },
  card: {
    background: 'linear-gradient(135deg, #e0c3fc 0%, #8ec5fc 100%)',
    padding: '40px',
    borderRadius: '15px',
    boxShadow: '0 10px 30px rgba(0,0,0,0.05)',
  },
  gridContainer: {
    display: 'grid',
    gridTemplateColumns: '1fr 1fr',
    gap: '25px', 
  },
  inputGroup: {
    display: 'flex',
    flexDirection: 'column',
    gap: '8px'
  },
  label: {
    fontWeight: '600',
    color: '#555',
    fontSize: '0.95rem',
    marginLeft: '4px'
  },
  select: {
    padding: '12px 15px',
    borderRadius: '8px',
    border: '1px solid #e0e0e0',
    fontSize: '1rem',
    backgroundColor: '#f9f9f9',
    width: '100%',
    outline: 'none',
    transition: 'border 0.3s ease',
    cursor: 'pointer'
  },
  successCard: {
    backgroundColor: '#e3f2fd',
    padding: '20px',
    borderRadius: '10px',
    marginBottom: '30px',
    textAlign: 'center',
    border: '1px solid #bbdefb'
  },
  link: {
    color: '#0d47a1',
    fontWeight: 'bold',
    wordBreak: 'break-all',
    textDecoration: 'none'
  }
};