// Rates readings for adults. Sources: pulse, oxygen and low blood pressure from
// NEWS2 (Royal College of Physicians, 2017), where its red score is 'critical';
// high blood pressure from the American Heart Association's categories.
// These are for a resting adult. They do not fit children or pregnancy.

const at = (level, direction = null) => ({ level, direction });

const RATE = {
  heart_rate(v) {
    if (v <= 40) return at('critical', 'low');
    if (v <= 50) return at('slight', 'low');
    if (v <= 90) return at('normal');
    if (v <= 110) return at('slight', 'high');
    if (v <= 130) return at('marked', 'high');
    return at('critical', 'high');
  },
  spo2(v) {
    if (v <= 91) return at('critical', 'low');
    if (v <= 93) return at('marked', 'low');
    if (v <= 95) return at('slight', 'low');
    return at('normal');
  },
  blood_pressure(systolic, diastolic) {
    if (systolic > 180 || diastolic > 120) return at('critical', 'high');
    if (systolic <= 90) return at('critical', 'low');
    if (systolic >= 140 || diastolic >= 90) return at('marked', 'high');
    if (systolic <= 100) return at('marked', 'low');
    if (systolic >= 120 || diastolic >= 80) return at('slight', 'high');
    return at('normal');
  },
};

/** {level: normal | slight | marked | critical, direction: low | high | null} */
export const rate = (kind, value, value2 = null) => RATE[kind](value, value2);
