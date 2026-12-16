// import React from 'react';
// import { Routes, Route } from 'react-router-dom';
// import './App.css';

// // Layouts & Guards
// import ProfessorLayout from './components/layout/ProfessorLayout';
// import AdminRoute from './components/layout/AdminRoute';

// // Public & Shared Pages
// import HomePage from './pages/HomePage';
// import LoginPage from './pages/LoginPage';
// import SignupPage from './pages/SignupPage';
// import ResultsPage from './pages/ResultsPage';

// // Student Pages
// import StudentDashboard from './pages/StudentDashboard';
// import QuizPage from './pages/QuizPage';
// import Quiz from './pages/Quiz';
// import QuizResult from './pages/QuizResult';

// // Professor Pages
// import ProfessorDashboard from './pages/ProfessorDashboard';
// import ViewQuizzesPage from './pages/ViewQuizzesPage';
// import ViewQuestionsPage from './pages/ViewQuestionsPage';
// import EditQuestionsPage from './pages/EditQuestionsPage';
// import GenerateQuizPage from './pages/GenerateQuizPage';
// import QuizPreviewPage from './pages/QuizPreviewPage';
// import ProfessorResultsPage from './pages/ProfessorResultsPage';
// import ProfessorAnalyticsPage from './pages/ProfessorAnalyticsPage';
// import ManageStudentsPage from './pages/ManageStudentsPage';
// import GenerateCustomPaperPage from './pages/GenerateCustomPaperPage';
// import PaperPreviewPage from './pages/PaperPreviewPage';

// // Admin Pages
// import AdminDashboardHub from './pages/AdminDashboardHub';
// import AdminManageUsersPage from './pages/AdminManageUsersPage';
// import AdminSystemSetupPage from './pages/AdminSystemSetupPage';

// function App() {
//   return (
//     <div className="App">
//       <Routes>
//         {/* --- Public Routes --- */}
//         <Route path="/" element={<HomePage />} />
//         <Route path="/login" element={<LoginPage />} />
//         <Route path="/signup" element={<SignupPage />} />

//         {/* --- Student Routes --- */}
//         <Route path="/student/dashboard" element={<StudentDashboard />} />
//         <Route path="/quiz/:quizId" element={<QuizPage />} />
//         <Route path="/student/results" element={<ResultsPage role="student" />} />
//         <Route path="/take-quiz/:token" element={<Quiz />} />
//         <Route path="/result/:attemptId" element={<QuizResult />} />

//         {/* --- Professor Routes --- */}
//         <Route path="/professor/preview/:token" element={<QuizPreviewPage />} />
//         <Route path="/professor" element={<ProfessorLayout />}>
//           <Route path="dashboard" element={<ProfessorDashboard />} />
//           <Route path="quizzes" element={<ViewQuizzesPage />} />
//           <Route path="questions" element={<ViewQuestionsPage />} />
//           <Route path="quiz-results/:quizId" element={<ProfessorResultsPage />} />
//           <Route path="questions/add" element={<EditQuestionsPage isNew />} />
//           <Route path="questions/edit/:questionId" element={<EditQuestionsPage />} />
//           <Route path="results" element={<ResultsPage role="professor" />} />
//           <Route path="generate-quiz" element={<GenerateQuizPage />} />
//           <Route path="analytics" element={<ProfessorAnalyticsPage />} />
//           <Route path="students" element={<ManageStudentsPage />} />
//           <Route path="generate-paper" element={<GenerateCustomPaperPage />} />
//           <Route path="paper-preview/:paperId" element={<PaperPreviewPage />} />
//         </Route>

//         {/* --- Admin Routes (Secured via AdminRoute) --- */}
//         <Route
//           path="/admin/dashboard"
//           element={
//             <AdminRoute>
//               <AdminDashboardHub />
//             </AdminRoute>
//           }
//         />
//         <Route
//           path="/admin/users"
//           element={
//             <AdminRoute>
//               <AdminManageUsersPage />
//             </AdminRoute>
//           }
//         />
//         <Route
//           path="/admin/setup"
//           element={
//             <AdminRoute>
//               <AdminSystemSetupPage />
//             </AdminRoute>
//           }
//         />

//         {/* Single 404 catch-all at the bottom */}
//         <Route path="*" element={<h1>404: Page Not Found</h1>} />
//       </Routes>
//     </div>
//   );
// }

// export default App;

import React from 'react';
import { Routes, Route } from 'react-router-dom';
import './App.css';

// Layouts & Guards
import ProfessorLayout from './components/layout/ProfessorLayout';
import AdminRoute from './components/layout/AdminRoute';

// Public & Shared Pages
import HomePage from './pages/HomePage';
import LoginPage from './pages/LoginPage';
import SignupPage from './pages/SignupPage';
import ResultsPage from './pages/ResultsPage';

// Student Pages
import StudentDashboard from './pages/StudentDashboard';
import QuizPage from './pages/QuizPage';
import Quiz from './pages/Quiz';
import QuizResult from './pages/QuizResult';

// Professor Pages
import ProfessorDashboard from './pages/ProfessorDashboard';
import ViewQuizzesPage from './pages/ViewQuizzesPage';
import ViewQuestionsPage from './pages/ViewQuestionsPage';
import EditQuestionsPage from './pages/EditQuestionsPage';
import GenerateQuizPage from './pages/GenerateQuizPage';
import QuizPreviewPage from './pages/QuizPreviewPage';
import ProfessorResultsPage from './pages/ProfessorResultsPage';
import ProfessorAnalyticsPage from './pages/ProfessorAnalyticsPage';
import ManageStudentsPage from './pages/ManageStudentsPage';
import GenerateCustomPaperPage from './pages/GenerateCustomPaperPage';
import PaperPreviewPage from './pages/PaperPreviewPage';

// Admin Pages
import AdminDashboardHub from './pages/AdminDashboardHub';
import AdminManageUsersPage from './pages/AdminManageUsersPage';
import AdminSystemSetupPage from './pages/AdminSystemSetupPage';
import AdminPlansConfiguratorPage from './pages/AdminPlansConfiguratorPage';

function App() {
  return (
    <div className="App">
      <Routes>
        {/* --- Public Routes --- */}
        <Route path="/" element={<HomePage />} />
        <Route path="/login" element={<LoginPage />} />
        <Route path="/signup" element={<SignupPage />} />

        {/* --- Student Routes --- */}
        <Route path="/student/dashboard" element={<StudentDashboard />} />
        <Route path="/quiz/:quizId" element={<QuizPage />} />
        <Route path="/student/results" element={<ResultsPage role="student" />} />
        <Route path="/take-quiz/:token" element={<Quiz />} />
        <Route path="/result/:attemptId" element={<QuizResult />} />

        {/* --- Professor Routes --- */}
        <Route path="/professor/preview/:token" element={<QuizPreviewPage />} />
        <Route path="/professor" element={<ProfessorLayout />}>
          <Route path="dashboard" element={<ProfessorDashboard />} />
          <Route path="quizzes" element={<ViewQuizzesPage />} />
          <Route path="questions" element={<ViewQuestionsPage />} />
          <Route path="quiz-results/:quizId" element={<ProfessorResultsPage />} />
          <Route path="questions/add" element={<EditQuestionsPage isNew />} />
          <Route path="questions/edit/:questionId" element={<EditQuestionsPage />} />
          <Route path="results" element={<ResultsPage role="professor" />} />
          <Route path="generate-quiz" element={<GenerateQuizPage />} />
          <Route path="analytics" element={<ProfessorAnalyticsPage />} />
          <Route path="students" element={<ManageStudentsPage />} />
          <Route path="generate-paper" element={<GenerateCustomPaperPage />} />
          <Route path="paper-preview/:paperId" element={<PaperPreviewPage />} />
        </Route>

        {/* --- Admin Routes (Secured via AdminRoute) --- */}
        <Route
          path="/admin/dashboard"
          element={
            <AdminRoute>
              <AdminDashboardHub />
            </AdminRoute>
          }
        />
        <Route
          path="/admin/plans"
          element={
            <AdminRoute>
              <AdminPlansConfiguratorPage />
            </AdminRoute>
          }
        />
        <Route
          path="/admin/users"
          element={
            <AdminRoute>
              <AdminManageUsersPage />
            </AdminRoute>
          }
        />
        <Route
          path="/admin/setup"
          element={
            <AdminRoute>
              <AdminSystemSetupPage />
            </AdminRoute>
          }
        />

        {/* Single 404 catch-all at the bottom */}
        <Route path="*" element={<h1>404: Page Not Found</h1>} />
      </Routes>
    </div>
  );
}

export default App;