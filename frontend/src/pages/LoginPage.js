import React, { useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { loginUser } from '../api/apiService';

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

const FormInput = ({ label, type, name, value, onChange, placeholder }) => (
    <div className="form-input-group">
        <label htmlFor={name}>{label}</label>
        <div className="form-input-icon">
            <svg fill="none" stroke="currentColor" viewBox="0 0 24 24"></svg>
        </div>
        <input id={name} type={type} name={name} value={value} onChange={onChange} placeholder={placeholder} required />
    </div>
);

const MessageDisplay = ({ message, type }) => {
    if (!message) return null;
    return <div className={`message-display ${type}`}>{message}</div>;
};

export default function LoginPage() {
    const navigate = useNavigate();
    const [formData, setFormData] = useState({ email: "", password: "" });
    const [message, setMessage] = useState(null);
    const [isLoading, setIsLoading] = useState(false);

    const handleChange = (e) => setFormData({ ...formData, [e.target.name]: e.target.value });

    const handleSubmit = async (e) => {
        e.preventDefault();
        setIsLoading(true);
        setMessage(null);
        try {
            const deviceId = getOrCreateWebDeviceId();
            const response = await loginUser({
                ...formData,
                device_id: deviceId,
            });

            if (response.status === 200) {
                setMessage({ type: 'success', text: "Login successful! Redirecting..." });

                const data = response.data;
                const userRole = data.role || data.user?.role;

                localStorage.setItem('userRole', userRole);
                localStorage.setItem(DEVICE_ID_STORAGE_KEY, data.device_id || deviceId);
                if (data.session_token) {
                    localStorage.setItem(SESSION_TOKEN_STORAGE_KEY, data.session_token);
                }

                setTimeout(() => {
                    if (userRole === 'professor') {
                        navigate('/professor/dashboard');
                    } else if (userRole === 'student') {
                        navigate('/student/dashboard');
                    } else if (userRole === 'admin') {
                        navigate('/admin/dashboard');
                    } else {
                        setMessage({ type: 'error', text: "Login successful, but role unknown." });
                    }
                }, 1000);
            } else {
                setMessage({ type: 'error', text: response.data?.message || "Invalid credentials." });
            }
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
                    <FormInput label="Email" type="email" name="email" value={formData.email} onChange={handleChange} placeholder="Enter your email" />
                    <FormInput label="Password" type="password" name="password" value={formData.password} onChange={handleChange} placeholder="Enter your password" />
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