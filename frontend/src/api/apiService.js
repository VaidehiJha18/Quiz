import axios from 'axios';

// const API_BASE_URL = process.env.REACT_APP_API_URL || 'http://localhost:5000/';

// const API_BASE_URL = process.env.REACT_APP_API_URL || 'http://localhost:5000';
const API_BASE_URL = process.env.REACT_APP_API_URL || 'https://quiz-backend-ce4h.onrender.com';

const DEVICE_ID_STORAGE_KEY = 'single_device_id';
const SESSION_TOKEN_STORAGE_KEY = 'single_device_session_token';

function getWebDeviceIdForHeaders() {
  if (typeof window === 'undefined' || !window.localStorage) return '';
  let deviceId = window.localStorage.getItem(DEVICE_ID_STORAGE_KEY);
  if (!deviceId) {
    const randomPart =
      window.crypto && typeof window.crypto.randomUUID === 'function'
        ? window.crypto.randomUUID().replace(/-/g, '')
        : `${Date.now().toString(16)}_${Math.random().toString(16).slice(2)}`;
    deviceId = `web_${randomPart}`;
    window.localStorage.setItem(DEVICE_ID_STORAGE_KEY, deviceId);
  }
  return deviceId;
}

export const api = axios.create({
  baseURL: API_BASE_URL,
  withCredentials: true,
});

api.interceptors.request.use((config) => {
  const nextHeaders = { ...(config.headers || {}) };
  const deviceId = getWebDeviceIdForHeaders();
  if (deviceId && !nextHeaders['X-Device-Id']) {
    nextHeaders['X-Device-Id'] = deviceId;
  }
  const sessionToken =
    typeof window !== 'undefined' && window.localStorage
      ? window.localStorage.getItem(SESSION_TOKEN_STORAGE_KEY)
      : '';
  if (sessionToken && !nextHeaders['X-Session-Token']) {
    nextHeaders['X-Session-Token'] = sessionToken;
  }
  config.headers = nextHeaders;
  return config;
});

api.interceptors.response.use(
  (response) => response,
  (error) => {
    const status = error?.response?.status;
    const reqUrl = error?.config?.url || '';
    const isAuthEndpoint =
      reqUrl.includes('/auth/login') || reqUrl.includes('/auth/signup');

    if (status === 401 && !isAuthEndpoint && typeof window !== 'undefined') {
      const savedDeviceId = window.localStorage?.getItem(DEVICE_ID_STORAGE_KEY);
      window.localStorage?.removeItem(SESSION_TOKEN_STORAGE_KEY);
      window.localStorage?.removeItem('userRole');
      window.localStorage?.removeItem('token');
      window.localStorage?.removeItem('user');
      window.sessionStorage?.removeItem(SESSION_TOKEN_STORAGE_KEY);
      window.sessionStorage?.removeItem('user');
      if (savedDeviceId) {
        window.localStorage?.setItem(DEVICE_ID_STORAGE_KEY, savedDeviceId);
      }
      if (window.location.pathname !== '/login') {
        window.location.replace('/login');
      }
    }
    return Promise.reject(error);
  }
);

// Auth endpoints
export const loginUser = (data) => api.post('/auth/login', data);
export const registerUser = (data) => api.post('/auth/signup', data); 

// Quiz endpoints
export const fetchQuizzes = () => api.get('/prof/quizzes');
export const fetchQuizById = (id, config = {}) =>
  api.get(`/student/take-quiz/${id}`, {
    ...config,
    headers: { ...(config?.headers || {}) },
  });
export const submitQuiz = (id, data, config = {}) =>
  api.post(
    '/student/submit-quiz',
    { quizId: id, token: id, ...data },
    {
      ...config,
      headers: { ...(config?.headers || {}) },
    }
  );

// Professor endpoints
export const fetchQuestions = () => api.get('/prof/questions');
export const addQuestion = (data) => api.post('/prof/add_questions', data);
export const deleteQuestion = (id) => api.delete(`/prof/delete_question/${id}`);
export const updateQuestion = (id, data) => api.put(`/prof/questions/${id}`, data);
export const fetchQuestionById = (id) => api.get(`/prof/questions/${id}`);

// --- Professor Manage Students Endpoints ---

export const fetchCourseRoster = (courseId, divisionId) => {
    const params = { course_id: courseId };
    if (divisionId) params.division_id = divisionId;
    return api.get("/prof/course-roster", { params });
};

export const fetchStudentHistory = (studentId, courseId) => 
    api.get(`/prof/students/${studentId}/history?course_id=${courseId}`);

export const overrideStudentGrade = (attemptId, newScore) => 
    api.put(`/prof/attempts/${attemptId}/override`, { new_score: newScore });

// --- Dropdown API Calls (Add these to the bottom of apiService.js) ---

// 1. Get schools
export const fetchSchools = () => api.get('/prof/schools');

// 2. Get Programs (linked to schools)
export const fetchPrograms = (schoolId) => api.get(`/prof/programs?school_id=${schoolId}`);

// 3. Get Departments (linked to Program)
export const fetchDepartments = (programId) => api.get(`/prof/departments?program_id=${programId}`);

// 4. Get Courses (linked to Dept & Semester)
export const fetchCourses = (deptId, semester) => api.get(`/prof/courses?dept_id=${deptId}&semester=${semester}`);

// 5. Get Questions (linked to Course)
export const fetchQuestionsByCourse = (courseId) => api.get(`/prof/questions/by_course/${courseId}`);

// 6. Generate Quiz for selected Course
export const generateQuiz = (courseId) => api.post('/prof/generate', { course_id: courseId });

// 7. Fetch Quiz details by token for preview
export const fetchQuizPreview = (token) => api.get(`/prof/quiz-preview/${token}`);

// 8. Fetch courses specifically for the logged-in teacher
export const fetchTeacherCourses = () => api.get('/prof/my-courses');

// 9. Course stats (useful for debugging why generation fails)
export const fetchCourseStats = (courseId) => api.get(`/prof/course-stats?course_id=${courseId}`);

//  10. Fetch available divisions for a course (For Publish Modal)
export const fetchDivisions = (courseId) => api.get(`/prof/divisions?course_id=${courseId}`);

// 11. Publish Quiz (Updates status to 'Published')
export const publishQuiz = (quizId, data) => api.post(`/prof/quizzes/${quizId}/publish`, data);

// 12. Delete Quiz
export const deleteQuiz = (quizId) => api.delete(`/prof/quizzes/${quizId}`);

// STUDENT ENDPOINTS

// 13. Get Student Profile (Name, ID)
export const fetchStudentProfile = () => api.get('/auth/profile');

// 14. Get Student Dashboard (My Quizzes)
export const fetchStudentDashboard = () => api.get('/student/dashboard');

// 15. Submit Quiz Answers
export const submitStudentQuiz = (data, config = {}) =>
  api.post(`/student/submit-quiz`, data, {
    ...config,
    headers: { ...(config?.headers || {}) },
  });

// 16. Fetch Student Results (History)
export const fetchStudentResults = () => api.get('/student/results');

// 17. Fetch Quiz Questions for Taking Quiz
export const fetchQuizQuestions = (token, config = {}) =>
  api.get(`/student/take-quiz/${token}`, {
    ...config,
    headers: { ...(config?.headers || {}) },
  });

// By PRIYANKA: Admin APIs
export const getAdminStats = async () => {
  // ✅ FIX: Added 'api/' to the URL and removed the leading slash before it
  const response = await fetch(`${API_BASE_URL}api/admin/stats`, {
    headers: {
      'Authorization': `Bearer ${localStorage.getItem('token')}`
    }
  });
  if (!response.ok) throw new Error("Failed to fetch statistics");
  return await response.json();
};

export const getAdminUsers = async (searchTerm = '', school = 'All', branch = 'All', semester = 'All') => {
  try {
    // ✅ FIX: Added 'api/' to the URL
    const response = await fetch(`${API_BASE_URL}api/admin/users?search=${searchTerm}&school=${school}&branch=${branch}&semester=${semester}`, {
    headers: {
      'Authorization': `Bearer ${localStorage.getItem('token')}`
    }
  });
    // ✅ FIX: Changed response.data to response.json() because you are using fetch(), not axios here
    if (!response.ok) {
      throw new Error("Failed to fetch admin users");
    }
    return await response.json(); 
  } catch (error) {
    throw error;
  }
};

export const getAdminUserDetails = async (userId) => {
  // This one was already correct, keeping it as is!
  const response = await fetch(`http://localhost:5000/api/admin/users/${userId}`);
  if (!response.ok) {
    throw new Error('Failed to fetch user details');
  }
  return await response.json();
};

//Priyanka
export const uploadAdminRoster = async (file) => {
  // 1. Wrap the file in a FormData envelope
  const formData = new FormData();
  formData.append('file', file);

  // ✅ FIX: Added 'api/' to the URL
  const response = await fetch(`${API_BASE_URL}api/admin/users/upload`, {
    method: 'POST',
    body: formData, // Notice we don't use JSON.stringify here!
  });

  if (!response.ok) {
    const errorData = await response.json();
    throw new Error(errorData.error || 'Failed to upload roster');
  }
  
  return await response.json();
};

// --- ADMIN: DELETE USER ---
export const deleteAdminUser = async (userId) => {
  try {
    const response = await api.delete(`/api/admin/users/${userId}`);
    return response.data;
  } catch (error) {
    console.error("Error deleting user:", error);
    throw error;
  }
};

// --- ADMIN: UPDATE USER ---
export const updateAdminUser = async (userId, userData) => {
  try {
    const response = await api.put(`/api/admin/users/${userId}`, userData);
    return response.data;
  } catch (error) {
    console.error("Error updating user:", error);
    throw error;
  }
};

// --- ADMIN SETUP: SCHOOLS ---
export const getAdminSchools = async () => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/schools`, {
    headers: { 'Authorization': `Bearer ${localStorage.getItem('token')}` }
  });
  if (!response.ok) throw new Error("Failed to fetch schools");
  return await response.json();
};

export const addAdminSchool = async (name) => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/schools`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${localStorage.getItem('token')}`
    },
    body: JSON.stringify({ name })
  });
  if (!response.ok) throw new Error("Failed to add school");
  return await response.json();
};

export const deleteAdminSchool = async (schoolId) => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/schools/${schoolId}`, {
    method: 'DELETE',
    headers: { 'Authorization': `Bearer ${localStorage.getItem('token')}` }
  });
  if (!response.ok) {
    const errorData = await response.json();
    throw new Error(errorData.error || "Failed to delete school");
  }
  return await response.json();
};

// --- ADMIN SETUP: PROGRAMS (BRANCHES) ---
export const getAdminPrograms = async () => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/programs`, {
    headers: { 'Authorization': `Bearer ${localStorage.getItem('token')}` }
  });
  if (!response.ok) throw new Error("Failed to fetch programs");
  return await response.json();
};

export const addAdminProgram = async (name, schoolId) => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/programs`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${localStorage.getItem('token')}`
    },
    body: JSON.stringify({ name, school_id: schoolId })
  });
  if (!response.ok) throw new Error("Failed to add program");
  return await response.json();
};

export const deleteAdminProgram = async (programId) => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/programs/${programId}`, {
    method: 'DELETE',
    headers: { 'Authorization': `Bearer ${localStorage.getItem('token')}` }
  });
  if (!response.ok) {
    const errorData = await response.json();
    throw new Error(errorData.error || "Failed to delete program");
  }
  return await response.json();
};
// --- ADMIN SETUP: SEMESTERS ---
export const getAdminProgramSemesters = async () => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/program_semesters`, {
    headers: { 'Authorization': `Bearer ${localStorage.getItem('token')}` }
  });
  if (!response.ok) throw new Error("Failed to fetch program semesters");
  return await response.json();
};

export const addAdminProgramSemester = async (programId, semNo) => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/program_semesters`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${localStorage.getItem('token')}`
    },
    body: JSON.stringify({ program_id: programId, sem_no: semNo })
  });
  if (!response.ok) {
    const errorData = await response.json();
    throw new Error(errorData.error || "Failed to link semester");
  }
  return await response.json();
};

export const deleteAdminProgramSemester = async (programId, semesterId) => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/program_semesters/${programId}/${semesterId}`, {
    method: 'DELETE',
    headers: { 'Authorization': `Bearer ${localStorage.getItem('token')}` }
  });
  if (!response.ok) {
    const errorData = await response.json();
    throw new Error(errorData.error || "Failed to unlink semester");
  }
  return await response.json();
};

// --- ADMIN SETUP: DIVISIONS & BATCHES ---
export const getAdminMappings = async () => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/mappings`, {
    headers: { 'Authorization': `Bearer ${localStorage.getItem('token')}` }
  });
  if (!response.ok) throw new Error("Failed to fetch mappings");
  return await response.json();
};

export const addAdminMapping = async (payload) => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/mappings`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${localStorage.getItem('token')}`
    },
    body: JSON.stringify(payload)
  });
  if (!response.ok) {
    const errorData = await response.json();
    throw new Error(errorData.error || "Failed to map cohort");
  }
  return await response.json();
};

export const deleteAdminMapping = async (p_id, s_id, d_id, b_id) => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/mappings/${p_id}/${s_id}/${d_id}/${b_id}`, {
    method: 'DELETE',
    headers: { 'Authorization': `Bearer ${localStorage.getItem('token')}` }
  });
  if (!response.ok) {
    const errorData = await response.json();
    throw new Error(errorData.error || "Failed to unlink cohort");
  }
  return await response.json();
};

// --- ADMIN SETUP: COURSES ---
export const getAdminCourses = async () => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/courses`, {
    headers: { 'Authorization': `Bearer ${localStorage.getItem('token')}` }
  });
  if (!response.ok) throw new Error("Failed to fetch courses");
  return await response.json();
};

export const addAdminCourse = async (courseData) => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/courses`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${localStorage.getItem('token')}`
    },
    body: JSON.stringify(courseData)
  });
  if (!response.ok) {
    const errorData = await response.json();
    throw new Error(errorData.error || "Failed to create course");
  }
  return await response.json();
};

export const getAdminSemesterCourses = async () => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/semester_courses`, {
    headers: { 'Authorization': `Bearer ${localStorage.getItem('token')}` }
  });
  if (!response.ok) throw new Error("Failed to fetch semester courses");
  return await response.json();
};

export const linkAdminSemesterCourse = async (semesterId, courseId) => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/semester_courses`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${localStorage.getItem('token')}`
    },
    body: JSON.stringify({ semester_id: semesterId, course_id: courseId })
  });
  if (!response.ok) {
    const errorData = await response.json();
    throw new Error(errorData.error || "Failed to link course");
  }
  return await response.json();
};

export const unlinkAdminSemesterCourse = async (semesterId, courseId) => {
  const response = await fetch(`${API_BASE_URL}api/admin/setup/semester_courses/${semesterId}/${courseId}`, {
    method: 'DELETE',
    headers: { 'Authorization': `Bearer ${localStorage.getItem('token')}` }
  });
  if (!response.ok) {
    const errorData = await response.json();
    throw new Error(errorData.error || "Failed to unlink course");
  }
  return await response.json();
};

//new addition
// --- PHASE 2: EXAM PAPER GENERATION & ARCHIVE APIS ---

// 1. Upload Question Paper Document (PDF, DOCX, CSV)
export const uploadPaperDocument = (formData) => {
  return api.post('/prof/upload-paper-file', formData, {
    headers: { 'Content-Type': 'multipart/form-data' }
  });
};

// 2. Submit Custom Blueprint to Generate Exam Paper
export const generateCustomExamPaper = (blueprintData) => {
  return api.post('/prof/generate-custom-paper', blueprintData);
};

// 3. Fetch Past Exam Papers Archive
export const fetchPastExamPapers = (courseId) => {
  const url = courseId ? `/prof/past-papers?course_id=${courseId}` : '/prof/past-papers';
  return api.get(url);
};

// 4. Fetch Paper Details for Live Preview
export const fetchPaperFullDetails = (paperId) => {
  return api.get(`/prof/paper-details/${paperId}`);
};

// 5. Download Official Word (.docx) Paper
export const downloadPaperDocx = (paperId) => {
  return api.get(`/prof/export-paper-docx/${paperId}`, {
    responseType: 'blob'
  });
};

//❤️❤️❤️❤️
export const generateAIQuestions = async (formData) => {
  return await api.post('/prof/generate-ai-questions', formData, {
    headers: { 'Content-Type': 'multipart/form-data' }
  });
};

// 6. Generate AI Questions for a Specific Paper
export const generatePaperAIQuestions = (formData) => {
  return api.post('/prof/generate-paper-ai-questions', formData, {
    headers: { 'Content-Type': 'multipart/form-data' }
  });
};

export const uploadCourseSyllabus = (formData) => {
  return api.post('/prof/upload-syllabus', formData, {
    headers: { 'Content-Type': 'multipart/form-data' }
  });
};