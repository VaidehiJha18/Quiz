export const BASE_PACKAGE_MONTHLY = 399;

export const PRESET_PLANS = [
  {
    id: 'faculty-solo',
    name: '1. Faculty',
    buyer: 'Solo Tutor / Pilot',
    recommended: false,
    facultySeats: '1 Faculty',
    studentCohort: '100 Students',
    monthlyAttempts: '400 / mo (4 quizzes × 100)',
    infraCostText: '~₹200 / mo (Shared KVM 2)',
    perAttemptText: '~₹1.00 / attempt',
    monthlyPrice: 399,
    semesterPrice: 2250,
    annualPrice: 4199,
    sliderIndices: { faculty: 0, cohort: 0, hosting: 0 }
  },
  {
    id: 'department-pro',
    name: '2. Department Pro',
    buyer: 'e.g., CSE Dept',
    recommended: true,
    facultySeats: '25 Faculty',
    studentCohort: '2,500 Students',
    monthlyAttempts: '10,000 / mo (100 quizzes/mo)',
    infraCostText: '~₹1,250 / mo (KVM 2 slice + backups)',
    perAttemptText: '~₹0.25 / attempt',
    monthlyPrice: 2499,
    semesterPrice: 14100,
    annualPrice: 26390,
    sliderIndices: { faculty: 2, cohort: 2, hosting: 0 }
  },
  {
    id: 'institution-starter',
    name: '3. Institution Starter',
    buyer: 'Mid-Sized College',
    recommended: false,
    facultySeats: '200 Faculty',
    studentCohort: '20,000 Students',
    monthlyAttempts: '80,000 / mo (800 quizzes/mo)',
    infraCostText: '~₹3,500 / mo (Dedicated KVM 4 16 GB)',
    perAttemptText: '~₹0.09 / attempt',
    monthlyPrice: 6999,
    semesterPrice: 39490,
    annualPrice: 73900,
    sliderIndices: { faculty: 4, cohort: 4, hosting: 1 }
  },
  {
    id: 'institution-growth',
    name: '4. Institution Growth',
    buyer: 'Large Autonomous College',
    recommended: false,
    facultySeats: '500 Faculty',
    studentCohort: '50,000 Students',
    monthlyAttempts: '2,00,000 / mo (2,000 quizzes/mo)',
    infraCostText: '~₹5,500 / mo (KVM 8 + DB node)',
    perAttemptText: '~₹0.055 / attempt',
    monthlyPrice: 10999,
    semesterPrice: 61990,
    annualPrice: 116150,
    sliderIndices: { faculty: 5, cohort: 5, hosting: 1 }
  },
  {
    id: 'university-enterprise',
    name: '5. University Enterprise',
    buyer: 'Multi-Campus University',
    recommended: false,
    facultySeats: '1,000 Faculty',
    studentCohort: '1,00,000+ Students',
    monthlyAttempts: '4,00,000+ / mo (Dedicated Node)',
    infraCostText: '~₹9,000 / mo (Dedicated Cluster + VPC)',
    perAttemptText: '~₹0.045 / attempt',
    monthlyPrice: 17999,
    semesterPrice: 101500,
    annualPrice: 189990,
    sliderIndices: { faculty: 6, cohort: 6, hosting: 2 }
  }
];

export const FACULTY_SLIDER_STEPS = [
  { label: '1 Seat', addOnMonthly: 0, note: 'Base included (₹399/mo base package)' },
  { label: '10 Seats', addOnMonthly: 600, note: '+₹600 / mo' },
  { label: '25 Seats', addOnMonthly: 1200, note: '+₹1,200 / mo' },
  { label: '100 Seats', addOnMonthly: 2400, note: '+₹2,400 / mo' },
  { label: '200 Seats', addOnMonthly: 3600, note: '+₹3,600 / mo' },
  { label: '500 Seats', addOnMonthly: 5800, note: '+₹5,800 / mo' },
  { label: '1,000+ Seats', addOnMonthly: 8600, note: '+₹8,600 / mo' }
];

export const COHORT_SLIDER_STEPS = [
  { label: '100 Students', shortLabel: '100', attemptsLabel: '400 attempts/mo', addOnMonthly: 0, note: '100 Students (400 attempts/mo): Base included' },
  { label: '1,000 Students', shortLabel: '1,000', attemptsLabel: '4,000 attempts/mo', addOnMonthly: 450, note: '1,000 Students (4,000 attempts/mo): +₹450 / mo' },
  { label: '2,500 Students', shortLabel: '2,500', attemptsLabel: '10,000 attempts/mo', addOnMonthly: 900, note: '2,500 Students (10,000 attempts/mo): +₹900 / mo' },
  { label: '10,000 Students', shortLabel: '10,000', attemptsLabel: '40,000 attempts/mo', addOnMonthly: 1800, note: '10,000 Students (40,000 attempts/mo): +₹1,800 / mo' },
  { label: '20,000 Students', shortLabel: '20,000', attemptsLabel: '80,000 attempts/mo', addOnMonthly: 3000, note: '20,000 Students (80,000 attempts/mo): +₹3,000 / mo' },
  { label: '50,000 Students', shortLabel: '50,000', attemptsLabel: '2,00,000 attempts/mo', addOnMonthly: 4800, note: '50,000 Students (2,00,000 attempts/mo): +₹4,800 / mo' },
  { label: '1,00,000+ Students', shortLabel: '1,00,000+', attemptsLabel: '4,00,000+ attempts/mo', addOnMonthly: 9000, note: '1,00,000+ Students (4,00,000+ attempts/mo): +₹9,000 / mo' }
];

export const HOSTING_SLIDER_STEPS = [
  {
    label: 'Shared Cloud',
    shortLabel: 'Shared Cloud',
    addOnMonthly: 0,
    priceText: 'Included — ₹0/mo',
    description: "Hosted on Vigilyon's multi-tenant KVM cluster (vigilyon.in)."
  },
  {
    label: 'Dedicated KVM Node',
    shortLabel: 'Dedicated KVM Node',
    addOnMonthly: 3600,
    priceText: '+₹3,600 / mo',
    description: 'Your own dedicated KVM 2/4 VPS (~₹1,800/mo actual cost × 2 = ₹3,600/mo) + daily backups.'
  },
  {
    label: 'Private VPC + White-Label',
    shortLabel: 'Private VPC + White-Label',
    addOnMonthly: 5600,
    priceText: '+₹5,600 / mo',
    description: 'Isolated network, custom college domain (exams.college.ac.in), college logo/theme, and 99.9% uptime SLA (~₹2,800/mo actual cost × 2 = ₹5,600/mo).'
  }
];

export const BILLING_CADENCES = [
  { id: 'monthly', label: 'Monthly', months: 1, discountRate: 0, badge: '' },
  { id: 'semester', label: 'Semester', months: 6, discountRate: 0.06, badge: 'Save 6%' },
  { id: 'annual', label: 'Annual', months: 12, discountRate: 0.12, badge: 'Save 12%' }
];