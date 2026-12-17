import React, { useState, useMemo } from 'react';
import './QuestaraPricingDashboard.css';

const PRESET_TIERS = [
  {
    id: 'faculty-solo',
    badgeTitle: '1. Faculty (Solo)',
    subtitle: '1 Professor • Individual Authoring',
    recommended: false,
    seatsLabel: '1 Faculty Seat',
    papersLabel: '5 papers / mo',
    aiLabel: '15 AI uploads / mo',
    infraLabel: 'Shared slice on ₹40k/2-yr VPS (₹49 base)',
    aiBaseCost: 9,
    totalBaseWithAi: 299,
    rule: 'markup', // 50% Markup (Cost * 1.5)
    ruleBadge: '50% Markup',
    monthlyWithAi: 448,
    monthlyWithoutAi: 435,
    featuresSummary:
      'Blueprint builder, DB/bank/manual pick, KaTeX & .docx/.pdf export, basic cooldown & bank',
    supportSummary: '₹250/mo — Email/ticket support',
  },
  {
    id: 'department',
    badgeTitle: '2. Department',
    subtitle: '25 Faculty • Course & Syllabus Suite',
    recommended: true,
    seatsLabel: '25 Faculty Seats',
    papersLabel: '125 papers / mo',
    aiLabel: '250 AI uploads / mo',
    infraLabel: 'Half of Questara shared VPS slice (₹360 base)',
    aiBaseCost: 150,
    totalBaseWithAi: 1560,
    rule: 'markup', // 50% Markup (Cost * 1.5)
    ruleBadge: '50% Markup',
    monthlyWithAi: 2340,
    monthlyWithoutAi: 2115,
    featuresSummary:
      '25 seats, syllabus-unit AI mapping & review modal, cooldown history, CO/Bloom’s tags',
    supportSummary: '₹1,200/mo — Priority email + setup',
  },
  {
    id: 'campus',
    badgeTitle: '3. Campus',
    subtitle: '200 Faculty • Mid-Sized College',
    recommended: false,
    seatsLabel: '200 Faculty Seats',
    papersLabel: '1,000 papers / mo',
    aiLabel: '2,000 AI uploads / mo',
    infraLabel: 'Full Questara share on ₹40k/2-yr VPS (₹1,617 base)',
    aiBaseCost: 1200,
    totalBaseWithAi: 4117,
    rule: 'margin', // 50% Margin (Cost / 0.5)
    ruleBadge: '50% Margin',
    monthlyWithAi: 8234,
    monthlyWithoutAi: 5834,
    featuresSummary:
      '200 seats, multi-dept banks, custom .docx/.pdf headers, archive & CSV/XLSX import',
    supportSummary: '₹2,500/mo — Dedicated channel + exam help',
  },
  {
    id: 'enterprise',
    badgeTitle: '4. University Enterprise',
    subtitle: '500–1,000 Faculty • Central Exam Cell',
    recommended: false,
    seatsLabel: '500–1,000+ Seats',
    papersLabel: '5,000+ papers / mo',
    aiLabel: '10,000 AI uploads / mo',
    infraLabel: 'Expanded shared VPS + DB/backup buffer (₹7,025 base)',
    aiBaseCost: 6000,
    totalBaseWithAi: 12025,
    rule: 'margin', // 50% Margin (Cost / 0.5)
    ruleBadge: '50% Margin',
    monthlyWithAi: 24050,
    monthlyWithoutAi: 12050,
    featuresSummary:
      '500–1,000+ seats, unlimited blueprints & custom headers/rubrics, DB backups & audit logs',
    supportSummary: '₹5,000/mo — SLA + dedicated onboarding',
  },
];

const SEAT_OPTIONS = [
  { seats: 1, label: '1 Seat', baseAddOn: 435, note: 'Solo faculty authoring' },
  { seats: 25, label: '25 Seats', baseAddOn: 1680, note: 'Departmental course & syllabus suite' },
  { seats: 200, label: '200 Seats', baseAddOn: 5399, note: 'College-wide multi-dept exam workflow' },
  { seats: 750, label: '500–1,000+', baseAddOn: 11615, note: 'Central exam cell & university scale' },
];

const AI_CREDIT_OPTIONS = [
  { docs: 15, label: '15 docs / mo', addOnPrice: 13, note: 'Light solo slide/PDF extraction' },
  { docs: 250, label: '250 docs / mo', addOnPrice: 225, note: 'Department unit mapping & review modal' },
  { docs: 2000, label: '2,000 docs / mo', addOnPrice: 2400, note: 'Campus-wide syllabus & question ingestion' },
  { docs: 10000, label: '10,000 docs / mo', addOnPrice: 12000, note: 'High-volume institutional ingestion batch' },
];

const SCOPE_OPTIONS = [
  {
    id: 'standard',
    label: 'Standard Blueprints',
    pill: 'Standard Blueprints (Included — ₹0/mo)',
    addOnPrice: 0,
    description:
      'Mid/End-Sem layouts, KaTeX math rendering, and native .docx/.pdf export.',
  },
  {
    id: 'cooldown-headers',
    label: 'Dept Cooldown & Headers',
    pill: 'Dept Cooldown & Headers (+₹600/mo)',
    addOnPrice: 600,
    description:
      'Cooldown tracking (exam_question_usage_history), CO/Bloom’s tags, and department exam headers.',
  },
  {
    id: 'campus-sla',
    label: 'Campus Archive + SLA',
    pill: 'Campus Archive + SLA (+₹1,800/mo)',
    addOnPrice: 1800,
    description:
      'Past-paper archive browser, question reuse flags, and priority exam-week support SLA.',
  },
];

const BILLING_CYCLES = [
  { id: 'monthly', label: 'Monthly', sub: 'Standard', discount: 0, months: 1 },
  { id: 'semester', label: 'Semester', sub: 'Save 8%', discount: 0.08, months: 6 },
  { id: 'annual', label: 'Annual', sub: 'Save 12%', discount: 0.12, months: 12 },
];

const formatINR = (num) =>
  `₹${Math.round(Number(num) || 0).toLocaleString('en-IN')}`;

export default function QuestaraPricingDashboard({ onProceed }) {
  const [mode, setMode] = useState('preset'); // 'preset' | 'custom'
  const [selectedPresetId, setSelectedPresetId] = useState('department');
  const [includeAiIngest, setIncludeAiIngest] = useState(true);
  const [billingCycle, setBillingCycle] = useState('monthly');

  // Custom slider states
  const [seatIdx, setSeatIdx] = useState(0);
  const [aiIdx, setAiIdx] = useState(1);
  const [scopeIdx, setScopeIdx] = useState(0);

  const [showProposalModal, setShowProposalModal] = useState(false);
  const [copiedProposal, setCopiedProposal] = useState(false);

  const activePreset = useMemo(
    () => PRESET_TIERS.find((t) => t.id === selectedPresetId) || PRESET_TIERS[1],
    [selectedPresetId]
  );

  const activeSeat = SEAT_OPTIONS[seatIdx];
  const activeAi = AI_CREDIT_OPTIONS[aiIdx];
  const activeScope = SCOPE_OPTIONS[scopeIdx];
  const activeBilling = BILLING_CYCLES.find((b) => b.id === billingCycle) || BILLING_CYCLES[0];

  const calculation = useMemo(() => {
    if (mode === 'preset') {
      const monthlySubtotal = includeAiIngest
        ? activePreset.monthlyWithAi
        : activePreset.monthlyWithoutAi;
      const aiLineItem = includeAiIngest
        ? activePreset.monthlyWithAi - activePreset.monthlyWithoutAi
        : 0;

      const effectiveMonthly = Math.round(monthlySubtotal * (1 - activeBilling.discount));
      const totalBilled = effectiveMonthly * activeBilling.months;

      return {
        planName: activePreset.badgeTitle,
        seatsText: activePreset.seatsLabel,
        papersText: activePreset.papersLabel,
        aiText: includeAiIngest ? activePreset.aiLabel : 'Disabled (DB-Only)',
        aiCostDisplay: includeAiIngest ? `+${formatINR(aiLineItem)} / mo` : '₹0 / mo',
        scopeText: activePreset.ruleBadge,
        scopeCostDisplay: formatINR(activePreset.monthlyWithoutAi),
        monthlySubtotal,
        effectiveMonthly,
        totalBilled,
      };
    }

    const baseSeatPrice = activeSeat.baseAddOn;
    const aiAddOn = includeAiIngest ? activeAi.addOnPrice : 0;
    const scopeAddOn = activeScope.addOnPrice;
    const monthlySubtotal = baseSeatPrice + aiAddOn + scopeAddOn;
    const effectiveMonthly = Math.round(monthlySubtotal * (1 - activeBilling.discount));
    const totalBilled = effectiveMonthly * activeBilling.months;

    return {
      planName: 'Custom Slider Plan',
      seatsText: activeSeat.label,
      papersText: `${activeSeat.seats * 5} papers / mo (est.)`,
      aiText: includeAiIngest ? activeAi.label : 'Disabled (DB-Only)',
      aiCostDisplay: includeAiIngest ? `+${formatINR(aiAddOn)} / mo` : '₹0 / mo',
      scopeText: activeScope.label,
      scopeCostDisplay: scopeAddOn > 0 ? `+${formatINR(scopeAddOn)} / mo` : '₹0 / mo',
      monthlySubtotal,
      effectiveMonthly,
      totalBilled,
    };
  }, [mode, activePreset, includeAiIngest, activeBilling, activeSeat, activeAi, activeScope]);

  const loadDepartmentPreset = () => {
    setMode('custom');
    setSeatIdx(1); // 25 Seats
    setAiIdx(1); // 250 docs/mo
    setScopeIdx(1); // Dept Cooldown & Headers
    setIncludeAiIngest(true);
  };

  const proposalText = useMemo(() => {
    return [
      'QUESTARA — INSTITUTIONAL EXAM PAPER & BLUEPRINT QUOTE',
      '--------------------------------------------------------',
      `Configuration Mode : ${mode === 'preset' ? 'Pre-Selected Plan' : 'Custom Slider Plan'}`,
      `Selected Plan      : ${calculation.planName}`,
      `Authoring Seats    : ${calculation.seatsText}`,
      `Paper Volume       : ${calculation.papersText}`,
      `AI Ingestion       : ${includeAiIngest ? `Enabled (${calculation.aiText})` : 'Not Included (DB-Only Mode)'}`,
      `Paper & Support    : ${calculation.scopeText}`,
      `Billing Cycle      : ${activeBilling.label} (${activeBilling.sub})`,
      `Monthly Equivalent : ${formatINR(calculation.effectiveMonthly)} / mo`,
      `Total (${activeBilling.months} mo)     : ${formatINR(calculation.totalBilled)}`,
    ].join('\n');
  }, [mode, calculation, includeAiIngest, activeBilling]);

  const handleCopyProposal = async () => {
    try {
      await navigator.clipboard.writeText(proposalText);
      setCopiedProposal(true);
      setTimeout(() => setCopiedProposal(false), 2000);
    } catch {
      setCopiedProposal(false);
    }
  };

  const handleContinue = () => {
    const payload = {
      mode,
      planName: calculation.planName,
      includeAiIngest,
      aiCredits: includeAiIngest ? (mode === 'preset' ? activePreset.aiLabel : activeAi.label) : null,
      scope: mode === 'preset' ? activePreset.id : activeScope.id,
      billingCycle: activeBilling.id,
      monthlyPrice: calculation.effectiveMonthly,
      totalPrice: calculation.totalBilled,
    };
    if (typeof onProceed === 'function') {
      onProceed(payload);
    } else {
      setShowProposalModal(true);
    }
  };

  return (
    <div className="q-config-wrapper">
      {/* Top Header Row */}
      <div className="q-header-row">
        <div>
          <h1 className="q-title">Configure Institutional Plan</h1>
          <p className="q-subtitle">
            Customize faculty seats, optional AI question ingestion, and exam blueprint &amp; support scope—or choose a pre-selected plan.
          </p>
        </div>

        <div className="q-mode-switcher" role="tablist" aria-label="Configuration Mode">
          <button
            type="button"
            role="tab"
            aria-selected={mode === 'preset'}
            className={`q-mode-btn ${mode === 'preset' ? 'active' : ''}`}
            onClick={() => setMode('preset')}
          >
            Pre-Selected Plans
          </button>
          <button
            type="button"
            role="tab"
            aria-selected={mode === 'custom'}
            className={`q-mode-btn ${mode === 'custom' ? 'active' : ''}`}
            onClick={() => setMode('custom')}
          >
            Configure Your Own Plan
          </button>
        </div>
      </div>

      {/* Optional AI Ingestion Bar */}
      <div className="q-ai-toggle-banner">
        <div className="q-ai-toggle-info">
          <span className="q-ai-badge">OPTIONAL MODULE</span>
          <div>
            <div className="q-ai-heading">AI Document Ingestion (PDF / PPTX / DOCX Syllabus Extraction)</div>
            <div className="q-ai-desc">
              {includeAiIngest
                ? 'Included / active: extracts questions & maps syllabus units with Gemini AI. Uncheck to use DB-only authoring at a lower price.'
                : 'Unchecked (DB-Only Mode): AI ingestion charges are removed. Base question bank, blueprints, KaTeX & .docx/.pdf export remain active.'}
            </div>
          </div>
        </div>

        <label className="q-switch-label">
          <input
            type="checkbox"
            checked={includeAiIngest}
            onChange={(e) => setIncludeAiIngest(e.target.checked)}
          />
          <span className="q-switch-slider" />
          <span className="q-switch-text">{includeAiIngest ? 'AI Ingest: ON' : 'AI Ingest: OFF'}</span>
        </label>
      </div>

      {/* Main Two-Column Grid */}
      <div className="q-main-grid">
        {/* Left Column: Preset Cards OR Custom Sliders */}
        <div className="q-left-card">
          {mode === 'preset' ? (
            <>
              <div className="q-card-top-meta">
                <div>
                  <h2 className="q-section-title">
                    Pre-Selected Plans ({includeAiIngest ? 'With AI Ingest' : 'DB-Only — AI Excluded'})
                  </h2>
                  <p className="q-section-sub">
                    Select a ready-made institutional tier or{' '}
                    <button
                      type="button"
                      className="q-inline-link"
                      onClick={() => setMode('custom')}
                    >
                      configure your own plan instead
                    </button>
                    .
                  </p>
                </div>
                <span className="q-vps-pill">Shared ₹40k / 2-Yr VPS</span>
              </div>

              <div className="q-preset-grid">
                {PRESET_TIERS.map((tier) => {
                  const isSelected = tier.id === selectedPresetId;
                  const monthlyPrice = includeAiIngest
                    ? tier.monthlyWithAi
                    : tier.monthlyWithoutAi;
                  const annualPrice = Math.round(monthlyPrice * 12 * 0.88);

                  return (
                    <div
                      key={tier.id}
                      onClick={() => setSelectedPresetId(tier.id)}
                      className={`q-tier-card ${isSelected ? 'selected' : ''} ${
                        tier.recommended ? 'recommended' : ''
                      }`}
                    >
                      {tier.recommended && (
                        <span className="q-recommended-tag">RECOMMENDED</span>
                      )}

                      <div className="q-tier-header">
                        <div className="q-tier-name">{tier.badgeTitle}</div>
                        <div className="q-tier-sub">{tier.subtitle}</div>
                      </div>

                      <div className="q-tier-price-row">
                        <span className="q-tier-price">{formatINR(monthlyPrice)}</span>
                        <span className="q-tier-unit">/ mo</span>
                      </div>
                      <div className="q-tier-annual">
                        ~{formatINR(annualPrice)} / yr (12% annual savings)
                      </div>

                      <div className="q-tier-specs">
                        <div><strong>Seats:</strong> {tier.seatsLabel}</div>
                        <div><strong>Volume:</strong> {tier.papersLabel}</div>
                        <div>
                          <strong>AI Ingest:</strong>{' '}
                          {includeAiIngest ? tier.aiLabel : 'Excluded (₹0 AI cost)'}
                        </div>
                        <div><strong>Infra:</strong> {tier.infraLabel}</div>
                        <div><strong>Support:</strong> {tier.supportSummary}</div>
                      </div>
                    </div>
                  );
                })}
              </div>
            </>
          ) : (
            <>
              <div className="q-card-top-meta">
                <div>
                  <h2 className="q-section-title">Configure Your Own Plan</h2>
                  <p className="q-section-sub">
                    Adjust faculty seats, optional AI ingestion credits, and paper &amp; support scope.{' '}
                    <button
                      type="button"
                      className="q-inline-link"
                      onClick={loadDepartmentPreset}
                    >
                      Load Department Preset
                    </button>
                  </p>
                </div>
                <button
                  type="button"
                  className="q-inline-link"
                  onClick={() => setMode('preset')}
                >
                  Use a pre-selected plan instead
                </button>
              </div>

              {/* Slider 1 — Faculty Authoring Seats */}
              <div className="q-slider-box">
                <div className="q-slider-top">
                  <span className="q-slider-label">Slider 1 — Faculty Authoring Seats</span>
                  <span className="q-slider-value-pill">
                    {activeSeat.label} ({formatINR(activeSeat.baseAddOn)}/mo)
                  </span>
                </div>
                <input
                  type="range"
                  min={0}
                  max={SEAT_OPTIONS.length - 1}
                  step={1}
                  value={seatIdx}
                  onChange={(e) => setSeatIdx(Number(e.target.value))}
                  className="q-range-input"
                />
                <div className="q-slider-ticks">
                  {SEAT_OPTIONS.map((opt, idx) => (
                    <span
                      key={opt.label}
                      className={idx === seatIdx ? 'active-tick' : ''}
                      onClick={() => setSeatIdx(idx)}
                    >
                      {opt.label}
                    </span>
                  ))}
                </div>
                <p className="q-slider-help">{activeSeat.note}</p>
              </div>

              {/* Slider 2 — Optional AI Document Ingestion Credits */}
              <div className={`q-slider-box ${!includeAiIngest ? 'disabled-box' : ''}`}>
                <div className="q-slider-top">
                  <span className="q-slider-label">
                    Slider 2 — Monthly AI Document Ingestion Credits
                  </span>
                  <span className="q-slider-value-pill">
                    {includeAiIngest
                      ? `${activeAi.label} (+${formatINR(activeAi.addOnPrice)}/mo)`
                      : 'Off — ₹0/mo (DB-Only)'}
                  </span>
                </div>
                <input
                  type="range"
                  min={0}
                  max={AI_CREDIT_OPTIONS.length - 1}
                  step={1}
                  value={aiIdx}
                  disabled={!includeAiIngest}
                  onChange={(e) => setAiIdx(Number(e.target.value))}
                  className="q-range-input"
                />
                <div className="q-slider-ticks">
                  {AI_CREDIT_OPTIONS.map((opt, idx) => (
                    <span
                      key={opt.label}
                      className={includeAiIngest && idx === aiIdx ? 'active-tick' : ''}
                      onClick={() => includeAiIngest && setAiIdx(idx)}
                    >
                      {opt.label}
                    </span>
                  ))}
                </div>
                <p className="q-slider-help">
                  {includeAiIngest
                    ? activeAi.note
                    : 'Enable "AI Ingest: ON" above to select monthly AI ingestion volume.'}
                </p>
              </div>

              {/* Slider 3 — Institutional Paper & Support Scope */}
              <div className="q-slider-box">
                <div className="q-slider-top">
                  <span className="q-slider-label">
                    Slider 3 — Institutional Paper &amp; Support Scope
                  </span>
                  <span className="q-slider-value-pill">{activeScope.pill}</span>
                </div>
                <input
                  type="range"
                  min={0}
                  max={SCOPE_OPTIONS.length - 1}
                  step={1}
                  value={scopeIdx}
                  onChange={(e) => setScopeIdx(Number(e.target.value))}
                  className="q-range-input"
                />
                <div className="q-slider-ticks q-three-ticks">
                  {SCOPE_OPTIONS.map((opt, idx) => (
                    <span
                      key={opt.id}
                      className={idx === scopeIdx ? 'active-tick' : ''}
                      onClick={() => setScopeIdx(idx)}
                    >
                      {opt.label}
                    </span>
                  ))}
                </div>
                <p className="q-slider-help">{activeScope.description}</p>
              </div>
            </>
          )}
        </div>

        {/* Right Sticky Column: Plan Summary & Cost */}
        <aside className="q-summary-card">
          <h2 className="q-summary-title">Plan Summary &amp; Cost</h2>

          {/* Billing Cycle Selector */}
          <div className="q-cycle-grid">
            {BILLING_CYCLES.map((cycle) => (
              <button
                key={cycle.id}
                type="button"
                className={`q-cycle-btn ${billingCycle === cycle.id ? 'active' : ''}`}
                onClick={() => setBillingCycle(cycle.id)}
              >
                <span className="q-cycle-name">{cycle.label}</span>
                <span className="q-cycle-sub">{cycle.sub}</span>
              </button>
            ))}
          </div>

          {/* Summary Rows */}
          <div className="q-summary-rows">
            <div className="q-summary-row">
              <span>Selected Plan</span>
              <strong>{calculation.planName}</strong>
            </div>
            <div className="q-summary-row">
              <span>Faculty Seats</span>
              <strong>{calculation.seatsText}</strong>
            </div>
            <div className="q-summary-row">
              <span>Paper Volume</span>
              <strong>{calculation.papersText}</strong>
            </div>
            <div className="q-summary-row">
              <span>AI Ingestion</span>
              <strong>{calculation.aiText}</strong>
            </div>
            <div className="q-summary-row">
              <span>AI Ingest Add-On</span>
              <strong>{calculation.aiCostDisplay}</strong>
            </div>
            <div className="q-summary-row">
              <span>Paper &amp; Support</span>
              <strong>{calculation.scopeText}</strong>
            </div>
          </div>

          <div className="q-summary-divider" />

          <div className="q-total-box">
            <div className="q-total-line">
              <span>Monthly Equivalent</span>
              <span>{formatINR(calculation.effectiveMonthly)} / mo</span>
            </div>
            <div className="q-due-line">
              <span>Due ({activeBilling.label})</span>
              <span className="q-due-amount">{formatINR(calculation.totalBilled)}</span>
            </div>
          </div>

          <button type="button" className="q-cta-btn" onClick={handleContinue}>
            Continue with Configuration →
          </button>
        </aside>
      </div>

      {/* Proposal / Confirmation Modal */}
      {showProposalModal && (
        <div className="q-modal-backdrop" onClick={() => setShowProposalModal(false)}>
          <div className="q-modal-card" onClick={(e) => e.stopPropagation()}>
            <div className="q-modal-header">
              <h3>Questara Configuration Summary</h3>
              <button
                type="button"
                className="q-modal-close"
                onClick={() => setShowProposalModal(false)}
              >
                ✕
              </button>
            </div>
            <pre className="q-proposal-pre">{proposalText}</pre>
            <div className="q-modal-footer">
              <button type="button" className="q-btn-ghost" onClick={handleCopyProposal}>
                {copiedProposal ? 'Copied!' : 'Copy Summary'}
              </button>
              <button
                type="button"
                className="q-cta-btn q-cta-compact"
                onClick={() => setShowProposalModal(false)}
              >
                Done
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}