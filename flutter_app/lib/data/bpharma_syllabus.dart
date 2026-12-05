class SemesterInfo {
  final int semester;
  final int year;
  final String title;
  final List<String> subjects;

  const SemesterInfo({
    required this.semester,
    required this.year,
    required this.title,
    required this.subjects,
  });
}

const List<SemesterInfo> bPharmaSyllabus = [
  SemesterInfo(
    semester: 1,
    year: 1,
    title: 'Semester 1',
    subjects: [
      'Human Anatomy & Physiology I',
      'Pharmaceutical Analysis I',
      'Pharmaceutics I',
      'Pharmaceutical Inorganic Chemistry',
      'Communication Skills',
      'Remedial Biology / Mathematics',
    ],
  ),
  SemesterInfo(
    semester: 2,
    year: 1,
    title: 'Semester 2',
    subjects: [
      'Human Anatomy & Physiology II',
      'Pharmaceutical Organic Chemistry I',
      'Physical Pharmaceutics I',
      'Pharmaceutical Microbiology',
      'Pharmaceutical Engineering',
      'Environmental Sciences',
    ],
  ),
  SemesterInfo(
    semester: 3,
    year: 2,
    title: 'Semester 3',
    subjects: [
      'Pharmaceutical Organic Chemistry II',
      'Physical Pharmaceutics II',
      'Pharmaceutical Microbiology (Lab)',
      'Pharmaceutical Engineering (Lab)',
      'Pathophysiology',
    ],
  ),
  SemesterInfo(
    semester: 4,
    year: 2,
    title: 'Semester 4',
    subjects: [
      'Pharmaceutical Organic Chemistry III',
      'Medicinal Chemistry I',
      'Pharmacology I',
      'Pharmacognosy & Phytochemistry I',
      'Pharmaceutical Analysis II',
    ],
  ),
  SemesterInfo(
    semester: 5,
    year: 3,
    title: 'Semester 5',
    subjects: [
      'Medicinal Chemistry II',
      'Industrial Pharmacy I',
      'Pharmacology II',
      'Pharmacognosy & Phytochemistry II',
      'Pharmaceutical Jurisprudence',
      'Pharmaceutical Biotechnology',
    ],
  ),
  SemesterInfo(
    semester: 6,
    year: 3,
    title: 'Semester 6',
    subjects: [
      'Medicinal Chemistry III',
      'Industrial Pharmacy II',
      'Pharmacology III',
      'Quality Assurance',
      'Biopharmaceutics & Pharmacokinetics',
      'Herbal Drug Technology',
    ],
  ),
  SemesterInfo(
    semester: 7,
    year: 4,
    title: 'Semester 7',
    subjects: [
      'Instrumental Methods of Analysis',
      'Industrial Pharmacy III',
      'Biostatistics & Research Methodology',
      'Pharmaceutical Regulatory Science',
      'Elective I',
    ],
  ),
  SemesterInfo(
    semester: 8,
    year: 4,
    title: 'Semester 8',
    subjects: [
      'Pharmacy Practice',
      'Novel Drug Delivery System',
      'Pharmacovigilance',
      'Project Work',
      'Elective II',
    ],
  ),
];
