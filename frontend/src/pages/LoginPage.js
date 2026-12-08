import React, { useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { loginUser } from '../api/apiService'; // ✅ Import apiService

const DEVICE_ID_STORAGE_KEY = 'single_device_id';
const SESSION_TOKEN_STORAGE_KEY = 'single_device_session_token';

function getOrCreateWebDeviceId() {
    if (typeof window === 'undefined' || !window.localStorage) {
        return `web_${Date.now()}_${Math.random().toString(16).slice(2)}`;
    }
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

// --- Reusable Components (Keep these inside this file or import them) ---
const FormInput = ({ label, type, name, value, onChange, placeholder, icon }) => (
    <div className="form-input-group">
        <label htmlFor={name}>{label}</label>
        <div className="form-input-icon">
            <svg fill="none" stroke="currentColor" viewBox="0 0 24 24">{/* Icon paths */}</svg>
        </div>
        <input id={name} type={type} name={name} value={value} onChange={onChange} placeholder={placeholder} required />
    </div>
);
//priyanka
const MessageDisplay = ({ message, type }) => {
    if (!message) return null;
    // ✅ FIX: Added backticks (`) inside the curly braces
    return <div className={`message-display ${type}`}>{message}</div>;
};
//🍜🍜🍜
// --- Main LoginPage Component ---
export default function LoginPage() {
    const navigate = useNavigate();
    const [formData, setFormData] = useState({ email: "", password: "" });
    const [message, setMessage] = useState(null);
    const [isLoading, setIsLoading] = useState(false);

    const handleChange = (e) => setFormData({ ...formData, [e.target.name]: e.target.value });

    const attemptLogin = async (forceLogin = false) => {
        const deviceId = getOrCreateWebDeviceId();
        return loginUser({
            ...formData,
            device_id: deviceId,
            force_login: forceLogin,
        });
    };

    const handleSubmit = async (e) => {
        e.preventDefault();
        setIsLoading(true);
        setMessage(null);
        try {
            // ✅ Use apiService instead of fetch
            let response;
            try {
                response = await attemptLogin(false);
            } catch (err) {
                const status = err?.response?.status;
                const data = err?.response?.data || {};
                if (status === 409 && data.code === 'ACTIVE_SESSION_EXISTS') {
                    const confirmMsg =
                        data.message ||
                        "This account is already logged in on another device. Only one active session is allowed at a time. Logging in here will log you out from the other device. Continue?";
                    const userConfirmed = window.confirm(confirmMsg);
                    if (!userConfirmed) {
                        setMessage({
                            type: 'error',
                            text: "Login cancelled. Your existing session on the other device remains active.",
                        });
                        return;
                    }
                    response = await attemptLogin(true);
                } else {
                    throw err;
                }
            }

        //priyanka
        if (response.status === 200) {
    setMessage({ type: 'success', text: "Login successful! Redirecting..." });
    
    const data = response.data;
    
    // ✅ ROBUST CHECK: Look for role in both possible locations
    // 1. Check if it's directly in data (e.g., data.role)
    // 2. Check if it's nested in a user object (e.g., data.user.role)
    const userRole = data.role || data.user?.role;

    console.log("LOGIN DEBUG:", { roleFound: userRole, rawData: data }); // Check your console!

    localStorage.setItem('userRole', userRole);
    localStorage.setItem(DEVICE_ID_STORAGE_KEY, data.device_id || getOrCreateWebDeviceId());
    if (data.session_token) {
        localStorage.setItem(SESSION_TOKEN_STORAGE_KEY, data.session_token);
    }

    // setTimeout(() => {
    //     if (userRole === 'professor') {
    //         navigate('/professor/dashboard');
    //     } else if (userRole === 'student') {
    //         navigate('/student/dashboard');
    //     } else {
    //         console.error("Role mismatch or undefined:", userRole);
    //         // Optional: Show error to user instead of silent fail
    //         setMessage({ type: 'error', text: "Login successful, but role unknown." });
    //     }
    // }, 1500);
    setTimeout(() => {
        if (userRole === 'professor') {
            navigate('/professor/dashboard');
        } else if (userRole === 'student') {
            navigate('/student/dashboard');
        } else if (userRole === 'admin') {  // 👈 ADD THIS CONDITION
            navigate('/admin/dashboard'); 
        } else {
            console.error("Role mismatch or undefined:", userRole);
            // Optional: Show error to user instead of silent fail
            setMessage({ type: 'error', text: "Login successful, but role unknown." });
        }
    }, 1500);
} else {
                 setMessage({ type: 'error', text: response.data?.message || "Invalid credentials." });
            } //🍜🍜🍜
        } catch (err) {
            console.error("Login error:", err);
            const errorMessage = err.response?.data?.message || "Invalid credentials. Try again.";
            setMessage({ type: 'error', text: errorMessage });
        } finally {
            setIsLoading(false);
        }
    };

    return (
        <div className="page-container">
            <div className="card form-card">
                <h2>Login</h2>
                <MessageDisplay message={message?.text} type={message?.type} />
                <form onSubmit={handleSubmit} noValidate>
                    <FormInput label="Email" type="email" name="email" value={formData.email} onChange={handleChange} placeholder="Enter your email" icon="email" />
                    <FormInput label="Password" type="password" name="password" value={formData.password} onChange={handleChange} placeholder="Enter your password" icon="password" />
                    <button type="submit" className="btn btn-primary" style={{ width: '100%' }} disabled={isLoading}>
                        {isLoading ? 'Logging in...' : 'Login'}
                    </button>
                </form>
                <p className="form-toggle-text">
                    Don't have an account?{' '}
                    <Link to="/signup">
                        <span>Sign up here</span>
                    </Link>
                </p>
            </div>
        </div>
    );
}