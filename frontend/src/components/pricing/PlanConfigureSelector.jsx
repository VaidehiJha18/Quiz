import React, { useState } from 'react';
import QuestaraPricingDashboard from './QuestaraPricingDashboard';
import './PlanConfigureSelector.css';

const PRODUCTS = [
  {
    id: 'vigiliyon',
    name: 'Vigiliyon',
    badge: 'Proctored Quiz & Assessment Portal',
    description:
      'Timed division-scheduled quizzes, fullscreen & tab-switch anti-cheat tracking, automated grading, and student attempt analytics.',
    highlights: [
      'Division scheduling with conflict & time-window checks',
      'Fullscreen lockdown & real-time anti-cheat event logs',
      'Student attempt scorecards & CSV/Excel grade exports',
    ],
    startingPrice: '₹399 / mo',
    ctaLabel: 'Plan / Configure Vigiliyon',
  },
  {
    id: 'questara',
    name: 'Questara',
    badge: 'Exam Paper & Blueprint Suite',
    description:
      'Mid-Sem and End-Sem blueprint builder with Auto-Random, Bank Picker, and Manual KaTeX entry, optional AI syllabus ingestion, cooldown tracking, and .docx/.pdf export.',
    highlights: [
      'Mid-Sem (20M) & End-Sem (40M/60M) blueprints with OR logic',
      'Optional Gemini AI syllabus ingestion (toggleable off for DB-only)',
      'Cooldown history, CO/Bloom’s tags & .docx/.pdf export',
    ],
    startingPrice: '₹435 / mo',
    ctaLabel: 'Plan / Configure Questara',
  },
];

export default function PlanConfigureSelector({ onSelectProduct, renderVigiliyonConfigurator }) {
  const [activeProduct, setActiveProduct] = useState(null); // null | 'vigiliyon' | 'questara'

  const handleOpenProduct = (productId) => {
    setActiveProduct(productId);
    if (typeof onSelectProduct === 'function') {
      onSelectProduct(productId);
    }
  };

  if (activeProduct === 'questara') {
    return (
      <div className="ps-active-view">
        <div className="ps-topbar">
          <button
            type="button"
            className="ps-back-btn"
            onClick={() => setActiveProduct(null)}
          >
            ← Switch Product (Vigiliyon / Questara)
          </button>
          <span className="ps-active-tag">Active Configurator: Questara</span>
        </div>
        <QuestaraPricingDashboard />
      </div>
    );
  }

  if (activeProduct === 'vigiliyon') {
    return (
      <div className="ps-active-view">
        <div className="ps-topbar">
          <button
            type="button"
            className="ps-back-btn"
            onClick={() => setActiveProduct(null)}
          >
            ← Switch Product (Vigiliyon / Questara)
          </button>
          <span className="ps-active-tag">Active Configurator: Vigiliyon</span>
        </div>

        {typeof renderVigiliyonConfigurator === 'function' ? (
          renderVigiliyonConfigurator()
        ) : (
          <div className="ps-placeholder-box">
            <h2>Vigiliyon Plan &amp; Resource Configurator</h2>
            <p>
              Connect your Vigiliyon configurator component via the{' '}
              <code>renderVigiliyonConfigurator</code> prop or handle{' '}
              <code>onSelectProduct(&quot;vigiliyon&quot;)</code> in your router.
            </p>
          </div>
        )}
      </div>
    );
  }

  return (
    <div className="ps-container">
      <div className="ps-header">
        <h1 className="ps-title">Select a Product to Plan &amp; Configure</h1>
        <p className="ps-subtitle">
          Choose between <strong>Vigiliyon</strong> and <strong>Questara</strong> to view plans, customize resources, and calculate pricing.
        </p>
      </div>

      <div className="ps-cards-grid">
        {PRODUCTS.map((product) => (
          <div key={product.id} className={`ps-card ps-card-${product.id}`}>
            <div className="ps-card-top">
              <span className="ps-badge">{product.badge}</span>
              <h2 className="ps-card-title">{product.name}</h2>
              <p className="ps-card-desc">{product.description}</p>
            </div>

            <ul className="ps-feature-list">
              {product.highlights.map((item) => (
                <li key={item}>{item}</li>
              ))}
            </ul>

            <div className="ps-card-footer">
              <div className="ps-price-block">
                <span className="ps-price-label">Starts from</span>
                <span className="ps-price-value">{product.startingPrice}</span>
              </div>

              <button
                type="button"
                className="ps-configure-btn"
                onClick={() => handleOpenProduct(product.id)}
              >
                {product.ctaLabel} →
              </button>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}