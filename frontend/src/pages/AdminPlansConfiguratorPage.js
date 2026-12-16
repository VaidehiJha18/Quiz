import React, { useState } from 'react';
import AdminSidebar from '../components/layout/AdminSidebar';
import {
  BASE_PACKAGE_MONTHLY,
  PRESET_PLANS,
  FACULTY_SLIDER_STEPS,
  COHORT_SLIDER_STEPS,
  HOSTING_SLIDER_STEPS,
  BILLING_CADENCES
} from '../data/vigilyonPlansData';

const formatINR = (amount) =>
  `₹${Math.round(amount).toLocaleString('en-IN')}`;

export default function AdminPlansConfiguratorPage() {
  // Opens directly on "Configure Your Own Plan" ("custom") by default
  const [mode, setMode] = useState('custom'); // 'preset' | 'custom'
  const [selectedPlanId, setSelectedPlanId] = useState('department-pro');
  const [cadenceId, setCadenceId] = useState('monthly');

  // Slider indices
  const [facultyIdx, setFacultyIdx] = useState(0);   // 1 Seat
  const [cohortIdx, setCohortIdx] = useState(0);    // 100 Students
  const [hostingIdx, setHostingIdx] = useState(0);  // Shared Cloud

  const [savedQuote, setSavedQuote] = useState(null);

  const selectedPlan =
    PRESET_PLANS.find((p) => p.id === selectedPlanId) || PRESET_PLANS[1];

  const facultyStep = FACULTY_SLIDER_STEPS[facultyIdx];
  const cohortStep = COHORT_SLIDER_STEPS[cohortIdx];
  const hostingStep = HOSTING_SLIDER_STEPS[hostingIdx];
  const activeCadence =
    BILLING_CADENCES.find((c) => c.id === cadenceId) || BILLING_CADENCES[0];

  const customMonthlyTotal =
    BASE_PACKAGE_MONTHLY +
    facultyStep.addOnMonthly +
    cohortStep.addOnMonthly +
    hostingStep.addOnMonthly;

  const effectiveMonthlyPrice =
    mode === 'preset' ? selectedPlan.monthlyPrice : customMonthlyTotal;

  const getCadenceTotal = () => {
    if (mode === 'preset') {
      if (cadenceId === 'semester') return selectedPlan.semesterPrice;
      if (cadenceId === 'annual') return selectedPlan.annualPrice;
      return selectedPlan.monthlyPrice;
    }
    const rawTerm = customMonthlyTotal * activeCadence.months;
    return rawTerm * (1 - activeCadence.discountRate);
  };

  const totalDue = getCadenceTotal();
  const estimatedCustomInfraCost = Math.round(customMonthlyTotal * 0.5);

  const applyPresetToSliders = (plan) => {
    setSelectedPlanId(plan.id);
    setFacultyIdx(plan.sliderIndices.faculty);
    setCohortIdx(plan.sliderIndices.cohort);
    setHostingIdx(plan.sliderIndices.hosting);
    setSavedQuote(null);
  };

  const handleResetToRecommended = () => {
    const rec = PRESET_PLANS.find((p) => p.recommended) || PRESET_PLANS[1];
    applyPresetToSliders(rec);
    setMode('custom');
  };

  const handleApplyConfiguration = () => {
    setSavedQuote({
      mode,
      title: mode === 'preset' ? `${selectedPlan.name} (${selectedPlan.buyer})` : 'Custom Configured Plan',
      cadence: activeCadence.label,
      monthlyRate: effectiveMonthlyPrice,
      totalDue,
      details:
        mode === 'preset'
          ? `${selectedPlan.facultySeats} • ${selectedPlan.studentCohort} • ${selectedPlan.monthlyAttempts}`
          : `${facultyStep.label} • ${cohortStep.label} (${cohortStep.attemptsLabel}) • ${hostingStep.shortLabel}`
    });
  };

  return (
    <div style={{ display: 'flex', minHeight: '100vh', backgroundColor: '#f4f6f9' }}>
      <AdminSidebar />

      <div style={{ flex: 1, display: 'flex', flexDirection: 'column', minWidth: 0 }}>
        {/* Top Bar */}
        <div style={{
          height: '65px',
          backgroundColor: 'white',
          borderBottom: '1px solid #e0e0e0',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'space-between',
          padding: '0 30px',
          position: 'sticky',
          top: 0,
          zIndex: 10
        }}>
          <h3 style={{ margin: 0, color: '#3b2c55', fontWeight: '600' }}>
            Vigilyon Plan & Resource Configurator
          </h3>
          <span style={{
            fontSize: '12px',
            fontWeight: '600',
            color: '#4a3b69',
            backgroundColor: '#f0ecf9',
            padding: '6px 12px',
            borderRadius: '999px'
          }}>
            50% Gross Margin Model
          </span>
        </div>

        {/* Page Body */}
        <div style={{ padding: '28px 30px', maxWidth: '1380px', width: '100%', boxSizing: 'border-box', margin: '0 auto' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-end', flexWrap: 'wrap', gap: '16px', marginBottom: '24px' }}>
            <div>
              <h1 style={{ margin: '0 0 6px 0', fontSize: '26px', color: '#241b35' }}>
                Configure Institutional Plan
              </h1>
              <p style={{ margin: 0, fontSize: '14px', color: '#646e7d' }}>
                Customize faculty seats, student & attempt pools, and hosting infrastructure—or switch to pre-selected plans.
              </p>
            </div>

            {/* Mode Switcher */}
            <div style={{ display: 'inline-flex', backgroundColor: '#e7e3f0', padding: '4px', borderRadius: '10px' }}>
              <button
                type="button"
                onClick={() => { setMode('preset'); setSavedQuote(null); }}
                style={{
                  padding: '9px 16px',
                  borderRadius: '8px',
                  border: 'none',
                  cursor: 'pointer',
                  fontWeight: '600',
                  fontSize: '13px',
                  backgroundColor: mode === 'preset' ? '#3b2c55' : 'transparent',
                  color: mode === 'preset' ? 'white' : '#3b2c55'
                }}
              >
                Pre-Selected Plans
              </button>
              <button
                type="button"
                onClick={() => { setMode('custom'); setSavedQuote(null); }}
                style={{
                  padding: '9px 16px',
                  borderRadius: '8px',
                  border: 'none',
                  cursor: 'pointer',
                  fontWeight: '600',
                  fontSize: '13px',
                  backgroundColor: mode === 'custom' ? '#3b2c55' : 'transparent',
                  color: mode === 'custom' ? 'white' : '#3b2c55'
                }}
              >
                Configure Your Own Plan
              </button>
            </div>
          </div>

          {/* Two-Column Bluehost-Style Layout */}
          <div style={{
            display: 'grid',
            gridTemplateColumns: 'minmax(0, 1.75fr) minmax(320px, 0.9fr)',
            gap: '24px',
            alignItems: 'start'
          }}>
            {/* LEFT / MAIN COLUMN */}
            <div>
              {mode === 'custom' ? (
                <div style={{
                  backgroundColor: 'white',
                  borderRadius: '14px',
                  padding: '24px',
                  border: '1px solid #e4e7ec',
                  boxShadow: '0 2px 8px rgba(0,0,0,0.03)'
                }}>
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', marginBottom: '18px', flexWrap: 'wrap', gap: '8px' }}>
                    <div>
                      <h2 style={{ margin: 0, fontSize: '18px', color: '#241b35' }}>
                        Configure Your Own Plan (50% Margin Sliders)
                      </h2>
                      <p style={{ margin: '4px 0 0 0', fontSize: '13px', color: '#646e7d' }}>
                        <strong>Students</strong> = enrolled accounts; <strong>Monthly Attempts</strong> = quiz submissions per month (4 quizzes/student baseline).
                      </p>
                      <button
                        type="button"
                        onClick={handleResetToRecommended}
                        style={{
                          marginTop: '6px',
                          background: 'none',
                          border: 'none',
                          padding: 0,
                          color: '#5c3fa3',
                          fontWeight: '600',
                          fontSize: '12px',
                          cursor: 'pointer',
                          textDecoration: 'underline'
                        }}
                      >
                        Load Department Pro Preset
                      </button>
                    </div>

                    <button
                      type="button"
                      onClick={() => { setMode('preset'); setSavedQuote(null); }}
                      style={{
                        background: 'none',
                        border: 'none',
                        color: '#5c3fa3',
                        fontWeight: '600',
                        fontSize: '13px',
                        cursor: 'pointer',
                        textDecoration: 'underline'
                      }}
                    >
                      Use a pre-selected plan instead
                    </button>
                  </div>

                  {/* Slider 1: Faculty Authoring Seats */}
                  <div style={{
                    border: '1px solid #e6e9ef',
                    borderRadius: '12px',
                    padding: '18px',
                    marginBottom: '16px',
                    backgroundColor: '#fcfcfd'
                  }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '10px', flexWrap: 'wrap', gap: '8px' }}>
                      <span style={{ fontWeight: '700', fontSize: '14px', color: '#241b35' }}>
                        Slider 1 — Faculty Authoring Seats
                      </span>
                      <span style={{
                        backgroundColor: '#efeaff',
                        color: '#4a3288',
                        fontWeight: '700',
                        fontSize: '12px',
                        padding: '4px 10px',
                        borderRadius: '999px'
                      }}>
                        {facultyStep.label} ({facultyStep.addOnMonthly === 0 ? `Base ₹${BASE_PACKAGE_MONTHLY}/mo` : `+${formatINR(facultyStep.addOnMonthly)}/mo`})
                      </span>
                    </div>

                    <input
                      type="range"
                      min={0}
                      max={FACULTY_SLIDER_STEPS.length - 1}
                      step={1}
                      value={facultyIdx}
                      onChange={(e) => {
                        setFacultyIdx(Number(e.target.value));
                        setSavedQuote(null);
                      }}
                      style={{ width: '100%', accentColor: '#5c3fa3', cursor: 'pointer' }}
                    />

                    <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '11px', color: '#646e7d', marginTop: '6px' }}>
                      {FACULTY_SLIDER_STEPS.map((step, idx) => (
                        <span
                          key={step.label}
                          onClick={() => {
                            setFacultyIdx(idx);
                            setSavedQuote(null);
                          }}
                          style={{
                            cursor: 'pointer',
                            fontWeight: facultyIdx === idx ? '700' : '400',
                            color: facultyIdx === idx ? '#3b2c55' : '#646e7d'
                          }}
                        >
                          {step.label.replace(' Seats', '')}
                        </span>
                      ))}
                    </div>
                  </div>

                  {/* Slider 2: Student Cohort & Monthly Attempt Pool */}
                  <div style={{
                    border: '1px solid #e6e9ef',
                    borderRadius: '12px',
                    padding: '18px',
                    marginBottom: '16px',
                    backgroundColor: '#fcfcfd'
                  }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '10px', flexWrap: 'wrap', gap: '8px' }}>
                      <span style={{ fontWeight: '700', fontSize: '14px', color: '#241b35' }}>
                        Slider 2 — Student Cohort & Monthly Attempt Pool
                      </span>
                      <span style={{
                        backgroundColor: '#efeaff',
                        color: '#4a3288',
                        fontWeight: '700',
                        fontSize: '12px',
                        padding: '4px 10px',
                        borderRadius: '999px'
                      }}>
                        {cohortStep.label} • {cohortStep.attemptsLabel} ({cohortStep.addOnMonthly === 0 ? 'Base included' : `+${formatINR(cohortStep.addOnMonthly)}/mo`})
                      </span>
                    </div>

                    <input
                      type="range"
                      min={0}
                      max={COHORT_SLIDER_STEPS.length - 1}
                      step={1}
                      value={cohortIdx}
                      onChange={(e) => {
                        setCohortIdx(Number(e.target.value));
                        setSavedQuote(null);
                      }}
                      style={{ width: '100%', accentColor: '#5c3fa3', cursor: 'pointer' }}
                    />

                    <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '11px', color: '#646e7d', marginTop: '6px' }}>
                      {COHORT_SLIDER_STEPS.map((step, idx) => (
                        <span
                          key={step.label}
                          onClick={() => {
                            setCohortIdx(idx);
                            setSavedQuote(null);
                          }}
                          style={{
                            cursor: 'pointer',
                            fontWeight: cohortIdx === idx ? '700' : '400',
                            color: cohortIdx === idx ? '#3b2c55' : '#646e7d'
                          }}
                        >
                          {step.shortLabel}
                        </span>
                      ))}
                    </div>
                  </div>

                  {/* Slider 3: Server Hosting & Branding Tier */}
                  <div style={{
                    border: '1px solid #e6e9ef',
                    borderRadius: '12px',
                    padding: '18px',
                    backgroundColor: '#fcfcfd'
                  }}>
                    <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '10px', flexWrap: 'wrap', gap: '8px' }}>
                      <span style={{ fontWeight: '700', fontSize: '14px', color: '#241b35' }}>
                        Slider 3 — Server Hosting & Branding Tier (2× Cost)
                      </span>
                      <span style={{
                        backgroundColor: '#efeaff',
                        color: '#4a3288',
                        fontWeight: '700',
                        fontSize: '12px',
                        padding: '4px 10px',
                        borderRadius: '999px'
                      }}>
                        {hostingStep.shortLabel} ({hostingStep.priceText})
                      </span>
                    </div>

                    <input
                      type="range"
                      min={0}
                      max={HOSTING_SLIDER_STEPS.length - 1}
                      step={1}
                      value={hostingIdx}
                      onChange={(e) => {
                        setHostingIdx(Number(e.target.value));
                        setSavedQuote(null);
                      }}
                      style={{ width: '100%', accentColor: '#5c3fa3', cursor: 'pointer' }}
                    />

                    <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '11px', color: '#646e7d', marginTop: '6px' }}>
                      {HOSTING_SLIDER_STEPS.map((step, idx) => (
                        <span
                          key={step.label}
                          onClick={() => {
                            setHostingIdx(idx);
                            setSavedQuote(null);
                          }}
                          style={{
                            cursor: 'pointer',
                            fontWeight: hostingIdx === idx ? '700' : '400',
                            color: hostingIdx === idx ? '#3b2c55' : '#646e7d'
                          }}
                        >
                          {step.shortLabel}
                        </span>
                      ))}
                    </div>

                    <p style={{ margin: '12px 0 0 0', fontSize: '12px', color: '#4c5563' }}>
                      {hostingStep.description}
                    </p>
                  </div>
                </div>
              ) : (
                <div style={{
                  backgroundColor: 'white',
                  borderRadius: '14px',
                  padding: '24px',
                  border: '1px solid #e4e7ec',
                  boxShadow: '0 2px 8px rgba(0,0,0,0.03)'
                }}>
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '16px', flexWrap: 'wrap', gap: '8px' }}>
                    <div>
                      <h2 style={{ margin: 0, fontSize: '18px', color: '#241b35' }}>
                        Pre-Selected Plans (50% Gross Margin)
                      </h2>
                      <p style={{ margin: '4px 0 0 0', fontSize: '13px', color: '#646e7d' }}>
                        Select a ready-made institutional tier or switch to custom sliders.
                      </p>
                    </div>
                    <button
                      type="button"
                      onClick={() => { setMode('custom'); setSavedQuote(null); }}
                      style={{
                        background: 'none',
                        border: 'none',
                        color: '#5c3fa3',
                        fontWeight: '600',
                        fontSize: '13px',
                        cursor: 'pointer',
                        textDecoration: 'underline'
                      }}
                    >
                      Configure your own plan instead
                    </button>
                  </div>

                  <div style={{
                    display: 'grid',
                    gridTemplateColumns: 'repeat(auto-fit, minmax(210px, 1fr))',
                    gap: '14px'
                  }}>
                    {PRESET_PLANS.map((plan) => {
                      const isActive = plan.id === selectedPlan.id;
                      return (
                        <div
                          key={plan.id}
                          onClick={() => applyPresetToSliders(plan)}
                          style={{
                            position: 'relative',
                            borderRadius: '12px',
                            padding: '16px',
                            cursor: 'pointer',
                            border: isActive ? '2px solid #5c3fa3' : '1px solid #dce1e8',
                            backgroundColor: isActive ? '#faf8ff' : '#ffffff',
                            transition: 'all 0.15s ease',
                            display: 'flex',
                            flexDirection: 'column',
                            justifyContent: 'space-between',
                            gap: '10px'
                          }}
                        >
                          {plan.recommended && (
                            <span style={{
                              position: 'absolute',
                              top: '-10px',
                              right: '12px',
                              backgroundColor: '#5c3fa3',
                              color: 'white',
                              fontSize: '10px',
                              fontWeight: '700',
                              padding: '3px 8px',
                              borderRadius: '999px',
                              letterSpacing: '0.4px'
                            }}>
                              RECOMMENDED
                            </span>
                          )}

                          <div>
                            <div style={{ fontWeight: '700', fontSize: '15px', color: '#241b35' }}>
                              {plan.name}
                            </div>
                            <div style={{ fontSize: '12px', color: '#646e7d', marginBottom: '10px' }}>
                              {plan.buyer}
                            </div>
                            <div style={{ fontSize: '20px', fontWeight: '700', color: '#3b2c55', marginBottom: '4px' }}>
                              {formatINR(plan.monthlyPrice)}
                              <span style={{ fontSize: '12px', fontWeight: '500', color: '#646e7d' }}> / mo</span>
                            </div>
                            <div style={{ fontSize: '11px', color: '#5c3fa3', fontWeight: '600', marginBottom: '10px' }}>
                              {plan.perAttemptText}
                            </div>
                          </div>

                          <div style={{
                            borderTop: '1px solid #eef0f4',
                            paddingTop: '10px',
                            fontSize: '12px',
                            color: '#3f4754',
                            display: 'flex',
                            flexDirection: 'column',
                            gap: '4px'
                          }}>
                            <div><strong>Seats:</strong> {plan.facultySeats}</div>
                            <div><strong>Cohort:</strong> {plan.studentCohort}</div>
                            <div><strong>Attempts:</strong> {plan.monthlyAttempts}</div>
                            <div style={{ color: '#646e7d', fontSize: '11px' }}>
                              <strong>Infra:</strong> {plan.infraCostText}
                            </div>
                          </div>
                        </div>
                      );
                    })}
                  </div>
                </div>
              )}
            </div>

            {/* RIGHT / SUMMARY & CALCULATOR CARD */}
            <div style={{
              position: 'sticky',
              top: '88px',
              backgroundColor: 'white',
              borderRadius: '14px',
              padding: '24px',
              border: '1px solid #e4e7ec',
              boxShadow: '0 4px 14px rgba(0,0,0,0.05)'
            }}>
              <h3 style={{ margin: '0 0 14px 0', fontSize: '18px', color: '#241b35' }}>
                Plan Summary & Cost
              </h3>

              {/* Billing Cadence Selector */}
              <div style={{
                display: 'grid',
                gridTemplateColumns: 'repeat(3, 1fr)',
                gap: '8px',
                marginBottom: '18px'
              }}>
                {BILLING_CADENCES.map((cadence) => {
                  const active = cadence.id === cadenceId;
                  return (
                    <button
                      key={cadence.id}
                      type="button"
                      onClick={() => { setCadenceId(cadence.id); setSavedQuote(null); }}
                      style={{
                        padding: '10px 6px',
                        borderRadius: '10px',
                        cursor: 'pointer',
                        border: active ? '2px solid #5c3fa3' : '1px solid #dce1e8',
                        backgroundColor: active ? '#5c3fa3' : '#f9fafb',
                        color: active ? 'white' : '#241b35',
                        display: 'flex',
                        flexDirection: 'column',
                        alignItems: 'center',
                        gap: '2px'
                      }}
                    >
                      <span style={{ fontSize: '12px', fontWeight: '700' }}>{cadence.label}</span>
                      <span style={{ fontSize: '10px', opacity: active ? 0.95 : 0.7 }}>
                        {cadence.badge || 'Standard'}
                      </span>
                    </button>
                  );
                })}
              </div>

              {/* Active Selection Details */}
              <div style={{
                backgroundColor: '#f8f9fb',
                borderRadius: '10px',
                padding: '14px',
                marginBottom: '16px',
                fontSize: '13px',
                color: '#3f4754',
                display: 'flex',
                flexDirection: 'column',
                gap: '8px'
              }}>
                <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                  <span style={{ color: '#646e7d' }}>Selection Mode:</span>
                  <strong>{mode === 'preset' ? selectedPlan.name : 'Custom Slider Plan'}</strong>
                </div>

                {mode === 'preset' ? (
                  <>
                    <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                      <span style={{ color: '#646e7d' }}>Faculty Seats:</span>
                      <span>{selectedPlan.facultySeats}</span>
                    </div>
                    <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                      <span style={{ color: '#646e7d' }}>Student Cohort:</span>
                      <span>{selectedPlan.studentCohort}</span>
                    </div>
                    <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                      <span style={{ color: '#646e7d' }}>Monthly Attempts:</span>
                      <span>{selectedPlan.monthlyAttempts}</span>
                    </div>
                    <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                      <span style={{ color: '#646e7d' }}>Allocated Infra:</span>
                      <span>{selectedPlan.infraCostText}</span>
                    </div>
                  </>
                ) : (
                  <>
                    <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                      <span style={{ color: '#646e7d' }}>Base Package:</span>
                      <span>{formatINR(BASE_PACKAGE_MONTHLY)} / mo</span>
                    </div>
                    <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                      <span style={{ color: '#646e7d' }}>Faculty ({facultyStep.label}):</span>
                      <span>+{formatINR(facultyStep.addOnMonthly)} / mo</span>
                    </div>
                    <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                      <span style={{ color: '#646e7d' }}>Cohort ({cohortStep.label}):</span>
                      <span>+{formatINR(cohortStep.addOnMonthly)} / mo</span>
                    </div>
                    <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                      <span style={{ color: '#646e7d' }}>Attempt Pool:</span>
                      <span>{cohortStep.attemptsLabel}</span>
                    </div>
                    <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                      <span style={{ color: '#646e7d' }}>Hosting ({hostingStep.shortLabel}):</span>
                      <span>+{formatINR(hostingStep.addOnMonthly)} / mo</span>
                    </div>
                    <div style={{ display: 'flex', justifyContent: 'space-between' }}>
                      <span style={{ color: '#646e7d' }}>Est. Infra Cost (50%):</span>
                      <span>~{formatINR(estimatedCustomInfraCost)} / mo</span>
                    </div>
                  </>
                )}
              </div>

              {/* Total Calculation */}
              <div style={{
                borderTop: '1px solid #e4e7ec',
                paddingTop: '14px',
                marginBottom: '18px'
              }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: '13px', color: '#646e7d', marginBottom: '6px' }}>
                  <span>Monthly Equivalent</span>
                  <span>{formatINR(effectiveMonthlyPrice)} / mo</span>
                </div>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'baseline' }}>
                  <span style={{ fontWeight: '700', fontSize: '15px', color: '#241b35' }}>
                    Due ({activeCadence.label})
                  </span>
                  <span style={{ fontWeight: '800', fontSize: '24px', color: '#3b2c55' }}>
                    {formatINR(totalDue)}
                  </span>
                </div>
              </div>

              <button
                type="button"
                onClick={handleApplyConfiguration}
                style={{
                  width: '100%',
                  padding: '13px 18px',
                  backgroundColor: '#5c3fa3',
                  color: 'white',
                  border: 'none',
                  borderRadius: '10px',
                  fontSize: '14px',
                  fontWeight: '700',
                  cursor: 'pointer'
                }}
              >
                Continue with Configuration →
              </button>

              {savedQuote && (
                <div style={{
                  marginTop: '14px',
                  padding: '12px',
                  borderRadius: '10px',
                  backgroundColor: '#ecfdf3',
                  border: '1px solid #abefc6',
                  fontSize: '12px',
                  color: '#067647'
                }}>
                  <strong>Configuration Ready:</strong> {savedQuote.title} ({savedQuote.cadence}) —{' '}
                  <strong>{formatINR(savedQuote.totalDue)}</strong>
                  <div style={{ marginTop: '4px' }}>{savedQuote.details}</div>
                </div>
              )}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}