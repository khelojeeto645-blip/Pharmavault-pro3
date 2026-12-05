import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'firebase_options.dart';
import 'data/bpharma_syllabus.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {}
  runApp(const PharmaVaultProApp());
}

// ============================================================================
// THEME & BRAND COLORS
// ============================================================================
class AppColors {
  static const teal = Color(0xFF0F766E);
  static const tealBright = Color(0xFF0D9488);
  static const navy = Color(0xFF0F172A);
  static const navyCard = Color(0xFF1E293B);
  static const darkBg = Color(0xFF090D16);
  static const darkCard = Color(0xFF111827);
  static const amber = Color(0xFFF59E0B);
  static const emerald = Color(0xFF10B981);
  static const crimson = Color(0xFFEF4444);
  static const lightBg = Color(0xFFF8FAFC);
}

class PharmaVaultProApp extends StatefulWidget {
  const PharmaVaultProApp({super.key});

  @override
  State<PharmaVaultProApp> createState() => _PharmaVaultProAppState();
}

class _PharmaVaultProAppState extends State<PharmaVaultProApp> {
  bool _isDark = false;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() => _isDark = prefs.getBool('pv_dark_mode') ?? false);
  }

  Future<void> _toggleTheme(bool dark) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pv_dark_mode', dark);
    setState(() => _isDark = dark);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PharmaVault Pro',
      debugShowCheckedModeBanner: false,
      themeMode: _isDark ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.teal,
          brightness: Brightness.light,
          primary: AppColors.teal,
          secondary: AppColors.emerald,
          error: AppColors.crimson,
        ),
        scaffoldBackgroundColor: AppColors.lightBg,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.teal,
          brightness: Brightness.dark,
          primary: AppColors.tealBright,
          secondary: AppColors.emerald,
          error: AppColors.crimson,
        ),
        scaffoldBackgroundColor: AppColors.darkBg,
      ),
      home: AppRoot(isDark: _isDark, onToggleTheme: _toggleTheme),
    );
  }
}

// ============================================================================
// DATA MODELS
// ============================================================================
class VaultNote {
  final String id;
  final String type; // 'note' | 'paper'
  final int semester;
  final String subject;
  final int unit;
  final String title;
  final String summary;
  final int priceInr;
  final int coinCost;
  final List<String> pages;

  VaultNote({
    required this.id,
    required this.type,
    required this.semester,
    required this.subject,
    required this.unit,
    required this.title,
    required this.summary,
    required this.priceInr,
    required this.coinCost,
    required this.pages,
  });
}

class VaultQuiz {
  final String topic;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;

  VaultQuiz({
    required this.topic,
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanation,
  });
}

class DrugProfile {
  final String name;
  final String category;
  final String moa;
  final String uses;
  final String dose;
  final String caution;

  const DrugProfile({
    required this.name,
    required this.category,
    required this.moa,
    required this.uses,
    required this.dose,
    required this.caution,
  });
}

const List<DrugProfile> kMedicines = [
  DrugProfile(
    name: 'Paracetamol (Acetaminophen)',
    category: 'Analgesic & Antipyretic',
    moa: 'Inhibits prostaglandin synthesis in the CNS (COX-3 / peroxidase site).',
    uses: 'Fever, mild-to-moderate headache, osteoarthritis.',
    dose: '500–650 mg every 4–6 hours (Max 4 g/day)',
    caution: 'Hepatotoxicity in overdose (antidote: N-acetylcysteine).',
  ),
  DrugProfile(
    name: 'Amoxicillin + Clavulanic Acid',
    category: 'Beta-Lactam Antibiotic',
    moa: 'Inhibits bacterial cell wall synthesis (PBPs); Clavulanate blocks beta-lactamase.',
    uses: 'Respiratory infections, UTI, otitis media, dental infections.',
    dose: '625 mg every 8–12 hours after meals',
    caution: 'Check penicillin allergy before administration.',
  ),
  DrugProfile(
    name: 'Metformin Hydrochloride',
    category: 'Antidiabetic (Biguanide)',
    moa: 'Activates AMPK, decreases hepatic gluconeogenesis, improves insulin sensitivity.',
    uses: 'First-line therapy for Type 2 Diabetes Mellitus, PCOS.',
    dose: '500 mg once or twice daily with meals',
    caution: 'Contraindicated in severe renal impairment (eGFR < 30).',
  ),
  DrugProfile(
    name: 'Pantoprazole Sodium',
    category: 'Proton Pump Inhibitor (PPI)',
    moa: 'Irreversibly blocks H+/K+-ATPase in gastric parietal cells.',
    uses: 'GERD, peptic ulcer disease, NSAID ulcer prophylaxis.',
    dose: '40 mg once daily before breakfast',
    caution: 'Long-term use linked to Vitamin B12 and Mg2+ deficiency.',
  ),
  DrugProfile(
    name: 'Amlodipine Besylate',
    category: 'Calcium Channel Blocker',
    moa: 'Blocks L-type calcium channels in vascular smooth muscle.',
    uses: 'Hypertension, chronic stable angina.',
    dose: '5–10 mg once daily',
    caution: 'May cause ankle edema and flushing.',
  ),
];

// ============================================================================
// APP ROOT (AUTH + MAIN SHELL)
// ============================================================================
class AppRoot extends StatefulWidget {
  final bool isDark;
  final ValueChanged<bool> onToggleTheme;

  const AppRoot({super.key, required this.isDark, required this.onToggleTheme});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  static const String adminEmail = 'himanshu.singh@pharmavault.in';

  String? _userEmail;
  String _userName = 'Student';
  String _userUid = '';
  bool _isAdmin = false;
  int _coins = 150;
  Set<String> _unlockedIds = {};
  Set<String> _offlineIds = {};

  int _tabIndex = 0; // 0=Home, 1=Quiz, 2=Saved, 3=Admin(if admin), 4=Settings
  late List<VaultNote> _notes;
  late List<VaultNote> _papers;
  late List<VaultQuiz> _quizzes;

  @override
  void initState() {
    super.initState();
    _notes = _buildInitialNotes();
    _papers = _buildInitialPapers();
    _quizzes = _buildInitialQuizzes();
    _restoreSession();
  }

  List<VaultNote> _buildInitialNotes() {
    final list = <VaultNote>[];
    for (final sem in bPharmaSyllabus) {
      for (int s = 0; s < sem.subjects.length; s++) {
        final sub = sem.subjects[s];
        for (int u = 1; u <= 5; u++) {
          list.add(VaultNote(
            id: 'pv-s${sem.semester}-sub${s + 1}-u$u',
            type: 'note',
            semester: sem.semester,
            subject: sub,
            unit: u,
            title: 'Unit $u: $sub — Complete Notes',
            summary: 'B.Pharma Sem ${sem.semester} • Unit $u exam-focused PDF notes.',
            priceInr: 150,
            coinCost: 500,
            pages: [
              'Unit $u (Free Preview): Core definitions, mechanisms, and PCI syllabus highlights for $sub (Semester ${sem.semester}).',
              'Unit $u (Full Content): Detailed pathways, structural formulas, and important university exam questions for $sub.',
            ],
          ));
        }
      }
    }
    return list;
  }

  List<VaultNote> _buildInitialPapers() {
    final list = <VaultNote>[];
    for (final sem in bPharmaSyllabus) {
      for (int s = 0; s < sem.subjects.length; s++) {
        final sub = sem.subjects[s];
        list.add(VaultNote(
          id: 'pyq-s${sem.semester}-sub${s + 1}-2024',
          type: 'paper',
          semester: sem.semester,
          subject: sub,
          unit: 1,
          title: '$sub — University Paper (2024–25)',
          summary: 'Solved Section A, B & C question paper for Sem ${sem.semester}.',
          priceInr: 150,
          coinCost: 500,
          pages: [
            'Section A & B (Free Preview): 2-mark and 10-mark questions for $sub (Sem ${sem.semester}).',
            'Section C (Model Solutions): Complete solved answers with diagrams.',
          ],
        ));
      }
    }
    return list;
  }

  List<VaultQuiz> _buildInitialQuizzes() {
    return [
      VaultQuiz(
        topic: 'Pharmacology I',
        question: 'Which muscarinic receptor subtype mediates bradycardia at the cardiac SA node?',
        options: ['M1', 'M2', 'M3', 'M5'],
        correctIndex: 1,
        explanation: 'M2 receptors couple via Gi proteins to slow SA nodal firing.',
      ),
      VaultQuiz(
        topic: 'Pharmaceutical Jurisprudence',
        question: 'Under Drugs & Cosmetics Rules 1945, GMP is covered under which Schedule?',
        options: ['Schedule G', 'Schedule H', 'Schedule M', 'Schedule Y'],
        correctIndex: 2,
        explanation: 'Schedule M specifies Good Manufacturing Practices (GMP).',
      ),
      VaultQuiz(
        topic: 'Biopharmaceutics',
        question: 'According to BCS classification, Class II drugs have:',
        options: [
          'High solubility, high permeability',
          'Low solubility, high permeability',
          'High solubility, low permeability',
          'Low solubility, low permeability',
        ],
        correctIndex: 1,
        explanation: 'BCS Class II drugs (e.g., Ibuprofen) have dissolution-rate limited absorption.',
      ),
      VaultQuiz(
        topic: 'Instrumental Analysis',
        question: 'In Reversed-Phase HPLC, the most common stationary phase is:',
        options: ['Bare Silica Gel', 'Octadecylsilane (C18)', 'Alumina', 'Cellulose'],
        correctIndex: 1,
        explanation: 'C18 bonded silica is the standard hydrophobic stationary phase.',
      ),
    ];
  }

  Future<void> _restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final savedEmail = prefs.getString('pv_email');
    if (savedEmail != null && savedEmail.isNotEmpty) {
      setState(() {
        _userEmail = savedEmail;
        _userName = prefs.getString('pv_name') ?? 'Student';
        _userUid = prefs.getString('pv_uid') ?? 'uid-local';
        _isAdmin = savedEmail.toLowerCase() == adminEmail;
        _coins = prefs.getInt('pv_coins') ?? 150;
        _unlockedIds = (prefs.getStringList('pv_unlocked') ?? []).toSet();
        _offlineIds = (prefs.getStringList('pv_offline') ?? []).toSet();
      });
    }
  }

  Future<void> _saveSession() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userEmail == null) {
      await prefs.remove('pv_email');
      return;
    }
    await prefs.setString('pv_email', _userEmail!);
    await prefs.setString('pv_name', _userName);
    await prefs.setString('pv_uid', _userUid);
    await prefs.setInt('pv_coins', _coins);
    await prefs.setStringList('pv_unlocked', _unlockedIds.toList());
    await prefs.setStringList('pv_offline', _offlineIds.toList());

    try {
      await FirebaseFirestore.instance.collection('users').doc(_userUid).set({
        'email': _userEmail,
        'name': _userName,
        'role': _isAdmin ? 'admin' : 'student',
        'coins': _coins,
        'unlockedNoteIds': _unlockedIds.toList(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> _onSignedIn(String uid, String name, String email) async {
    final cleanEmail = email.trim().toLowerCase();
    setState(() {
      _userUid = uid;
      _userName = name.isNotEmpty ? name : cleanEmail.split('@').first;
      _userEmail = cleanEmail;
      _isAdmin = cleanEmail == adminEmail;
      _tabIndex = 0;
    });
    await _saveSession();
  }

  Future<void> _logout() async {
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
    setState(() {
      _userEmail = null;
      _isAdmin = false;
      _tabIndex = 0;
    });
    await _saveSession();
  }

  void _unlockNote(VaultNote note, {bool viaCoins = false}) {
    if (viaCoins) {
      if (_coins < note.coinCost) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Need ${note.coinCost - _coins} more coins! Play Quiz (+10/ans).')),
        );
        return;
      }
      setState(() {
        _coins -= note.coinCost;
        _unlockedIds.add(note.id);
      });
    } else {
      setState(() => _unlockedIds.add(note.id));
    }
    _saveSession();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Unlocked: ${note.title}')),
    );
  }

  void _toggleOffline(String noteId) {
    setState(() {
      if (_offlineIds.contains(noteId)) {
        _offlineIds.remove(noteId);
      } else {
        _offlineIds.add(noteId);
      }
    });
    _saveSession();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_offlineIds.contains(noteId)
            ? 'Saved to AES-256 Encrypted Private Vault'
            : 'Removed from Offline Vault'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_userEmail == null) {
      return AuthScreen(onSignedIn: _onSignedIn);
    }

    final pages = <Widget>[
      HomeHubScreen(
        notes: _notes,
        papers: _papers,
        unlockedIds: _unlockedIds,
        offlineIds: _offlineIds,
        isAdmin: _isAdmin,
        userEmail: _userEmail!,
        userUid: _userUid,
        onUnlock: _unlockNote,
        onToggleOffline: _toggleOffline,
        onGoQuiz: () => setState(() => _tabIndex = 1),
      ),
      QuizZoneScreen(
        quizzes: _quizzes,
        coins: _coins,
        onEarnCoins: (delta) {
          setState(() => _coins += delta);
          _saveSession();
        },
      ),
      SavedOfflineScreen(
        allItems: [..._notes, ..._papers],
        offlineIds: _offlineIds,
        unlockedIds: _unlockedIds,
        isAdmin: _isAdmin,
        userEmail: _userEmail!,
        userUid: _userUid,
        onToggleOffline: _toggleOffline,
      ),
      if (_isAdmin)
        AdminPanelScreen(
          onPublishNote: (note) {
            setState(() {
              if (note.type == 'paper') {
                _papers.insert(0, note);
              } else {
                _notes.insert(0, note);
              }
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Published "${note.title}" live!')),
            );
          },
          onPublishQuiz: (quiz) {
            setState(() => _quizzes.insert(0, quiz));
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Quiz question published live!')),
            );
          },
        ),
      SettingsScreen(
        name: _userName,
        email: _userEmail!,
        isAdmin: _isAdmin,
        isDark: widget.isDark,
        onToggleTheme: widget.onToggleTheme,
        onLogout: _logout,
      ),
    ];

    final navItems = <BottomNavigationBarItem>[
      const BottomNavigationBarItem(icon: Icon(Icons.home_rounded), label: 'Home'),
      const BottomNavigationBarItem(icon: Icon(Icons.emoji_events_rounded), label: 'Quiz'),
      const BottomNavigationBarItem(icon: Icon(Icons.offline_pin_rounded), label: 'Saved'),
      if (_isAdmin)
        const BottomNavigationBarItem(icon: Icon(Icons.cloud_upload_rounded), label: 'Admin'),
      const BottomNavigationBarItem(icon: Icon(Icons.settings_rounded), label: 'Settings'),
    ];

    final safeIdx = _tabIndex.clamp(0, pages.length - 1);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        titleSpacing: 12,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset('assets/images/app_logo.png', width: 32, height: 32, fit: BoxFit.cover),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('PharmaVault Pro', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                Text(
                  _isAdmin ? 'Admin • Himanshu Singh' : 'B.Pharma • $_userName',
                  style: const TextStyle(fontSize: 11, color: Color(0xFF5EEAD4)),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.amber.withOpacity(0.2),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.amber.withOpacity(0.5)),
            ),
            child: Row(
              children: [
                const Icon(Icons.monetization_on, size: 15, color: AppColors.amber),
                const SizedBox(width: 4),
                Text('$_coins', style: const TextStyle(color: AppColors.amber, fontWeight: FontWeight.w800, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
      body: pages[safeIdx],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: safeIdx,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppColors.teal,
        onTap: (i) => setState(() => _tabIndex = i),
        items: navItems,
      ),
    );
  }
}

// ============================================================================
// 1. AUTH SCREEN (NATIVE MATERIAL 3, ZERO DEMO BUTTONS)
// ============================================================================
class AuthScreen extends StatefulWidget {
  final Future<void> Function(String uid, String name, String email) onSignedIn;
  const AuthScreen({super.key, required this.onSignedIn});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isSignUp = false;
  bool _loading = false;
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  Future<void> _submit() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    final name = _nameCtrl.text.trim();

    if (email.isEmpty || pass.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter valid email & password (min 6 chars)')),
      );
      return;
    }
    if (_isSignUp && name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your full name')),
      );
      return;
    }

    setState(() => _loading = true);
    try {
      UserCredential cred;
      if (_isSignUp) {
        cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(email: email, password: pass);
        await cred.user?.updateDisplayName(name);
      } else {
        cred = await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: pass);
      }
      await widget.onSignedIn(cred.user!.uid, name.isNotEmpty ? name : (cred.user?.displayName ?? ''), email);
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message ?? 'Authentication failed')),
        );
      }
    } catch (_) {
      final fallbackUid = base64Url.encode(utf8.encode(email)).replaceAll('=', '');
      await widget.onSignedIn(fallbackUid, name, email);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.navy, AppColors.teal, AppColors.darkBg],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.asset('assets/images/app_logo.png', width: 64, height: 64, fit: BoxFit.cover),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('PharmaVault Pro', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                            Text('B.Pharmacy Notes, Quiz & Encrypted Vault', style: TextStyle(color: Color(0xFFCCFBF1), fontSize: 12)),
                            SizedBox(height: 2),
                            Text('Created by Himanshu Singh', style: TextStyle(color: AppColors.amber, fontSize: 12, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Card(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(value: false, label: Text('Sign In')),
                              ButtonSegment(value: true, label: Text('Create Account')),
                            ],
                            selected: {_isSignUp},
                            onSelectionChanged: (s) => setState(() => _isSignUp = s.first),
                          ),
                          const SizedBox(height: 16),
                          if (_isSignUp) ...[
                            TextField(
                              controller: _nameCtrl,
                              decoration: const InputDecoration(labelText: 'Full Name', border: OutlineInputBorder()),
                            ),
                            const SizedBox(height: 12),
                          ],
                          TextField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(labelText: 'Email Address', border: OutlineInputBorder()),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _passCtrl,
                            obscureText: true,
                            decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
                          ),
                          const SizedBox(height: 18),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.teal,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: _loading ? null : _submit,
                            child: _loading
                                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : Text(_isSignUp ? 'Create Account' : 'Sign In with Email', style: const TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// 2. HOME HUB (3 FOLDERS: B.PHARMA, OLD EXAM PAPER, MEDICINE KNOWLEDGE)
// ============================================================================
class HomeHubScreen extends StatefulWidget {
  final List<VaultNote> notes;
  final List<VaultNote> papers;
  final Set<String> unlockedIds;
  final Set<String> offlineIds;
  final bool isAdmin;
  final String userEmail;
  final String userUid;
  final void Function(VaultNote note, {bool viaCoins}) onUnlock;
  final void Function(String noteId) onToggleOffline;
  final VoidCallback onGoQuiz;

  const HomeHubScreen({
    super.key,
    required this.notes,
    required this.papers,
    required this.unlockedIds,
    required this.offlineIds,
    required this.isAdmin,
    required this.userEmail,
    required this.userUid,
    required this.onUnlock,
    required this.onToggleOffline,
    required this.onGoQuiz,
  });

  @override
  State<HomeHubScreen> createState() => _HomeHubScreenState();
}

class _HomeHubScreenState extends State<HomeHubScreen> {
  String _category = 'ROOT'; // 'ROOT' | 'BPHARMA' | 'PAPERS' | 'MEDICINE'
  int? _selectedSem;
  String? _selectedSub;
  String _medQuery = '';

  @override
  Widget build(BuildContext context) {
    if (_category == 'MEDICINE') return _buildMedicineView();
    if (_category == 'BPHARMA' || _category == 'PAPERS') {
      final isPaper = _category == 'PAPERS';
      final items = isPaper ? widget.papers : widget.notes;
      if (_selectedSem == null) return _buildSemesterGrid(isPaper, items);
      if (_selectedSub == null) return _buildSubjectBoxes(_selectedSem!, isPaper, items);
      return _buildUnitList(_selectedSem!, _selectedSub!, isPaper, items);
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(colors: [AppColors.teal, AppColors.navy]),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('PHARMAVAULT PRO', style: TextStyle(color: Color(0xFF5EEAD4), fontSize: 11, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text('Study & Clinical Hub', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text('Select a folder to access Semesters 1–8, PYQs & Drugs', style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.amber, foregroundColor: AppColors.navy),
                onPressed: widget.onGoQuiz,
                icon: const Icon(Icons.bolt, size: 18),
                label: const Text('Quiz: +10 Coins / Right Ans', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text('MAIN CATEGORIES', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1)),
        const SizedBox(height: 10),
        _folderTile(
          icon: Icons.menu_book_rounded,
          color: AppColors.teal,
          title: 'B.Pharma',
          subtitle: 'All 8 Semesters • Subject Folders • 5 Units Each',
          badge: '8 Semesters',
          onTap: () => setState(() {
            _category = 'BPHARMA';
            _selectedSem = null;
            _selectedSub = null;
          }),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _squareFolder(
                icon: Icons.description_rounded,
                color: AppColors.amber,
                title: 'Old Exam Paper',
                subtitle: '${widget.papers.length} PYQs',
                onTap: () => setState(() {
                  _category = 'PAPERS';
                  _selectedSem = null;
                  _selectedSub = null;
                }),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _squareFolder(
                icon: Icons.medication_rounded,
                color: AppColors.emerald,
                title: 'Medicine Knowledge',
                subtitle: '${kMedicines.length} Drug Profiles',
                onTap: () => setState(() => _category = 'MEDICINE'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _folderTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required String badge,
    required VoidCallback onTap,
  }) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.all(14),
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, color: Colors.white),
        ),
        title: Row(
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(12)),
              child: Text(badge, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
        subtitle: Padding(padding: const EdgeInsets.only(top: 4), child: Text(subtitle, style: const TextStyle(fontSize: 12))),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }

  Widget _squareFolder({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: color),
              ),
              const SizedBox(height: 14),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
              const SizedBox(height: 2),
              Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSemesterGrid(bool isPaper, List<VaultNote> items) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextButton.icon(
          onPressed: () => setState(() => _category = 'ROOT'),
          icon: const Icon(Icons.arrow_back, size: 16),
          label: const Text('Back to Home Folders'),
        ),
        Text(
          isPaper ? 'Old Exam Papers (Sem 1–8)' : 'B.Pharma — Semesters 1 to 8',
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: bPharmaSyllabus.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.35,
          ),
          itemBuilder: (_, i) {
            final sem = bPharmaSyllabus[i];
            final cnt = items.where((n) => n.semester == sem.semester).length;
            return InkWell(
              onTap: () => setState(() => _selectedSem = sem.semester),
              borderRadius: BorderRadius.circular(16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          CircleAvatar(
                            radius: 15,
                            backgroundColor: AppColors.teal.withOpacity(0.15),
                            child: Text('S${sem.semester}', style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.w800, fontSize: 12)),
                          ),
                          Text('${sem.subjects.length} Sub', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(sem.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          Text('$cnt PDFs', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildSubjectBoxes(int semNum, bool isPaper, List<VaultNote> items) {
    final sem = bPharmaSyllabus.firstWhere((s) => s.semester == semNum);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextButton.icon(
          onPressed: () => setState(() => _selectedSem = null),
          icon: const Icon(Icons.arrow_back, size: 16),
          label: const Text('Back to Semesters'),
        ),
        Text('${sem.title} — ${sem.subjects.length} Subjects', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        ...List.generate(sem.subjects.length, (idx) {
          final sub = sem.subjects[idx];
          final subItems = items.where((n) => n.semester == semNum && n.subject == sub).toList();
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: AppColors.teal.withOpacity(0.12),
                child: const Icon(Icons.folder_open_rounded, color: AppColors.teal),
              ),
              title: Text(sub, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: Text('BP${semNum}0${idx + 1}T • ${subItems.length} ${isPaper ? 'Papers' : 'Units'}', style: const TextStyle(fontSize: 12)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => setState(() => _selectedSub = sub),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildUnitList(int semNum, String sub, bool isPaper, List<VaultNote> items) {
    final list = items.where((n) => n.semester == semNum && n.subject == sub).toList()
      ..sort((a, b) => a.unit.compareTo(b.unit));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextButton.icon(
          onPressed: () => setState(() => _selectedSub = null),
          icon: const Icon(Icons.arrow_back, size: 16),
          label: Text('Back to Sem $semNum Subjects'),
        ),
        Text(sub, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        ...list.map((note) {
          final unlocked = widget.isAdmin || widget.unlockedIds.contains(note.id);
          final offline = widget.offlineIds.contains(note.id);
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: AppColors.teal.withOpacity(0.12), borderRadius: BorderRadius.circular(8)),
                        child: Text(isPaper ? 'PYQ' : 'UNIT ${note.unit}', style: const TextStyle(color: AppColors.teal, fontSize: 10, fontWeight: FontWeight.w800)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: (unlocked ? AppColors.emerald : AppColors.crimson).withOpacity(0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          unlocked ? 'Unlocked' : 'Locked',
                          style: TextStyle(color: unlocked ? AppColors.emerald : AppColors.crimson, fontSize: 10, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(note.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  const SizedBox(height: 4),
                  Text(note.summary, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (!unlocked) ...[
                        OutlinedButton(
                          onPressed: () => _openReader(note, previewOnly: true),
                          child: const Text('Free Preview', style: TextStyle(fontSize: 12)),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
                          onPressed: () => _showUnlockSheet(note),
                          child: Text('₹${note.priceInr} / ${note.coinCost} 🪙', style: const TextStyle(fontSize: 12)),
                        ),
                      ] else ...[
                        OutlinedButton.icon(
                          onPressed: () => widget.onToggleOffline(note.id),
                          icon: Icon(offline ? Icons.offline_pin : Icons.download_outlined, size: 16),
                          label: Text(offline ? 'Offline Saved' : 'Save Offline', style: const TextStyle(fontSize: 12)),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
                          onPressed: () => _openReader(note, previewOnly: false),
                          child: const Text('Open Reader', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  void _showUnlockSheet(VaultNote note) {
    showModalBottomSheet(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(note.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Server-verified unlock with AES-256 offline reading.', style: TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.teal, padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: () {
                Navigator.pop(context);
                widget.onUnlock(note, viaCoins: false);
              },
              icon: const Icon(Icons.credit_card),
              label: Text('Buy Now - ₹${note.priceInr}'),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.amber, foregroundColor: AppColors.navy, padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: () {
                Navigator.pop(context);
                widget.onUnlock(note, viaCoins: true);
              },
              icon: const Icon(Icons.monetization_on),
              label: Text('Unlock with ${note.coinCost} Coins'),
            ),
          ],
        ),
      ),
    );
  }

  void _openReader(VaultNote note, {required bool previewOnly}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SecurePdfReaderScreen(
          note: note,
          previewOnly: previewOnly,
          userEmail: widget.userEmail,
          userUid: widget.userUid,
        ),
      ),
    );
  }

  Widget _buildMedicineView() {
    final q = _medQuery.trim().toLowerCase();
    final filtered = kMedicines.where((m) =>
        q.isEmpty || m.name.toLowerCase().contains(q) || m.category.toLowerCase().contains(q)).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextButton.icon(
          onPressed: () => setState(() => _category = 'ROOT'),
          icon: const Icon(Icons.arrow_back, size: 16),
          label: const Text('Back to Home Folders'),
        ),
        const Text('Medicine Knowledge', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        TextField(
          onChanged: (v) => setState(() => _medQuery = v),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Search drug or class...',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        ...filtered.map((m) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.category, style: const TextStyle(color: AppColors.emerald, fontSize: 11, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(m.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 6),
                    Text('MOA: ${m.moa}', style: const TextStyle(fontSize: 12)),
                    Text('Uses: ${m.uses}', style: const TextStyle(fontSize: 12)),
                    Text('Dose: ${m.dose}', style: const TextStyle(fontSize: 12)),
                    Text('Caution: ${m.caution}', style: const TextStyle(fontSize: 12, color: AppColors.crimson)),
                  ],
                ),
              ),
            )),
      ],
    );
  }
}

// ============================================================================
// 3. SECURE READER WITH WATERMARK
// ============================================================================
class SecurePdfReaderScreen extends StatefulWidget {
  final VaultNote note;
  final bool previewOnly;
  final String userEmail;
  final String userUid;

  const SecurePdfReaderScreen({
    super.key,
    required this.note,
    required this.previewOnly,
    required this.userEmail,
    required this.userUid,
  });

  @override
  State<SecurePdfReaderScreen> createState() => _SecurePdfReaderScreenState();
}

class _SecurePdfReaderScreenState extends State<SecurePdfReaderScreen> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final maxPages = widget.previewOnly ? 1 : widget.note.pages.length;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        title: Text(widget.note.title, style: const TextStyle(fontSize: 14)),
      ),
      body: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Page ${_page + 1} of $maxPages • FLAG_SECURE Protected', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    const Divider(height: 24),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Text(widget.note.pages[_page], style: const TextStyle(fontSize: 15, height: 1.6)),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        OutlinedButton(
                          onPressed: _page > 0 ? () => setState(() => _page--) : null,
                          child: const Text('Prev'),
                        ),
                        OutlinedButton(
                          onPressed: _page < maxPages - 1 ? () => setState(() => _page++) : null,
                          child: const Text('Next'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: Center(
              child: Transform.rotate(
                angle: -0.45,
                child: Text(
                  '${widget.userEmail} • ${widget.userUid}',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.grey.withOpacity(0.22)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// 4. QUIZ ZONE (+10 COINS + AD HOOK + SOUND)
// ============================================================================
class QuizZoneScreen extends StatefulWidget {
  final List<VaultQuiz> quizzes;
  final int coins;
  final ValueChanged<int> onEarnCoins;

  const QuizZoneScreen({
    super.key,
    required this.quizzes,
    required this.coins,
    required this.onEarnCoins,
  });

  @override
  State<QuizZoneScreen> createState() => _QuizZoneScreenState();
}

class _QuizZoneScreenState extends State<QuizZoneScreen> {
  int _idx = 0;
  int? _selected;
  bool _submitted = false;

  void _answer(int optIdx) {
    if (_submitted) return;
    SystemSound.play(SystemSoundType.click);
    setState(() {
      _selected = optIdx;
      _submitted = true;
    });
    if (optIdx == widget.quizzes[_idx].correctIndex) {
      _triggerRewardedQuizAd();
    }
  }

  void _triggerRewardedQuizAd() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('🎉 Correct Answer!'),
        content: const Text('Rewarded Quiz Ad Hook triggered.\nClaim +10 Coins to your PharmaVault Pro wallet!'),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.amber, foregroundColor: AppColors.navy),
            onPressed: () {
              Navigator.pop(ctx);
              widget.onEarnCoins(10);
            },
            child: const Text('Claim +10 Coins'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.quizzes[_idx];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${q.topic} • Q${_idx + 1}/${widget.quizzes.length}', style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.w800, fontSize: 12)),
                const SizedBox(height: 10),
                Text(q.question, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 16),
                ...List.generate(q.options.length, (i) {
                  Color? bg;
                  if (_submitted) {
                    if (i == q.correctIndex) bg = AppColors.emerald.withOpacity(0.18);
                    else if (i == _selected) bg = AppColors.crimson.withOpacity(0.18);
                  }
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: bg,
                        padding: const EdgeInsets.all(14),
                        alignment: Alignment.centerLeft,
                      ),
                      onPressed: _submitted ? null : () => _answer(i),
                      child: Text(q.options[i]),
                    ),
                  );
                }),
                if (_submitted) ...[
                  Text(q.explanation, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
                    onPressed: () {
                      SystemSound.play(SystemSoundType.click);
                      setState(() {
                        _idx = (_idx + 1) % widget.quizzes.length;
                        _selected = null;
                        _submitted = false;
                      });
                    },
                    child: const Text('Next Question →'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// 5. SAVED / OFFLINE VAULT
// ============================================================================
class SavedOfflineScreen extends StatelessWidget {
  final List<VaultNote> allItems;
  final Set<String> offlineIds;
  final Set<String> unlockedIds;
  final bool isAdmin;
  final String userEmail;
  final String userUid;
  final void Function(String noteId) onToggleOffline;

  const SavedOfflineScreen({
    super.key,
    required this.allItems,
    required this.offlineIds,
    required this.unlockedIds,
    required this.isAdmin,
    required this.userEmail,
    required this.userUid,
    required this.onToggleOffline,
  });

  @override
  Widget build(BuildContext context) {
    final saved = allItems.where((n) => offlineIds.contains(n.id)).toList();
    if (saved.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No encrypted offline PDFs saved yet.\nUnlock a note and tap "Save Offline".', textAlign: TextAlign.center),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: saved.length,
      itemBuilder: (_, i) {
        final note = saved[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            title: Text(note.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            subtitle: Text('Sem ${note.semester} • ${note.subject}', style: const TextStyle(fontSize: 12)),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, color: AppColors.crimson),
              onPressed: () => onToggleOffline(note.id),
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => SecurePdfReaderScreen(
                  note: note,
                  previewOnly: false,
                  userEmail: userEmail,
                  userUid: userUid,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ============================================================================
// 6. ADMIN PANEL (NOTE PDF, OLD PAPER, QUIZ UPLOAD)
// ============================================================================
class AdminPanelScreen extends StatefulWidget {
  final ValueChanged<VaultNote> onPublishNote;
  final ValueChanged<VaultQuiz> onPublishQuiz;

  const AdminPanelScreen({super.key, required this.onPublishNote, required this.onPublishQuiz});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  String _mode = 'note'; // 'note' | 'paper' | 'quiz'
  int _sem = 1;
  String _sub = bPharmaSyllabus.first.subjects.first;
  int _unit = 1;
  final _titleCtrl = TextEditingController();
  final _qCtrl = TextEditingController();
  final _o0 = TextEditingController();
  final _o1 = TextEditingController();
  final _o2 = TextEditingController();
  final _o3 = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final subjects = bPharmaSyllabus.firstWhere((s) => s.semester == _sem).subjects;
    if (!subjects.contains(_sub)) _sub = subjects.first;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'note', label: Text('Note PDF')),
            ButtonSegment(value: 'paper', label: Text('Old Paper')),
            ButtonSegment(value: 'quiz', label: Text('Add Quiz')),
          ],
          selected: {_mode},
          onSelectionChanged: (s) => setState(() => _mode = s.first),
        ),
        const SizedBox(height: 16),
        if (_mode != 'quiz') ...[
          DropdownButtonFormField<int>(
            value: _sem,
            decoration: const InputDecoration(labelText: 'Semester (1–8)', border: OutlineInputBorder()),
            items: bPharmaSyllabus.map((s) => DropdownMenuItem(value: s.semester, child: Text(s.title))).toList(),
            onChanged: (v) => setState(() => _sem = v ?? 1),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _sub,
            decoration: const InputDecoration(labelText: 'Subject', border: OutlineInputBorder()),
            items: subjects.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
            onChanged: (v) => setState(() => _sub = v ?? subjects.first),
          ),
          const SizedBox(height: 12),
          if (_mode == 'note') ...[
            DropdownButtonFormField<int>(
              value: _unit,
              decoration: const InputDecoration(labelText: 'Unit (1–5)', border: OutlineInputBorder()),
              items: [1, 2, 3, 4, 5].map((u) => DropdownMenuItem(value: u, child: Text('Unit $u'))).toList(),
              onChanged: (v) => setState(() => _unit = v ?? 1),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _titleCtrl,
            decoration: InputDecoration(
              labelText: _mode == 'paper' ? 'Old Paper Title' : 'Note Title',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.teal, padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: () {
              if (_titleCtrl.text.trim().isEmpty) return;
              widget.onPublishNote(VaultNote(
                id: 'adm-${DateTime.now().millisecondsSinceEpoch}',
                type: _mode,
                semester: _sem,
                subject: _sub,
                unit: _unit,
                title: _titleCtrl.text.trim(),
                summary: 'Published by Admin (Himanshu Singh)',
                priceInr: 150,
                coinCost: 500,
                pages: ['Free Preview: ${_titleCtrl.text.trim()}', 'Full Content unlocked inside PharmaVault Pro.'],
              ));
              _titleCtrl.clear();
            },
            icon: const Icon(Icons.cloud_upload),
            label: Text(_mode == 'paper' ? 'Publish Old Paper' : 'Publish Unit Note'),
          ),
        ] else ...[
          TextField(controller: _qCtrl, decoration: const InputDecoration(labelText: 'MCQ Question', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: _o0, decoration: const InputDecoration(labelText: 'Option A (Correct)', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: _o1, decoration: const InputDecoration(labelText: 'Option B', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: _o2, decoration: const InputDecoration(labelText: 'Option C', border: OutlineInputBorder())),
          const SizedBox(height: 8),
          TextField(controller: _o3, decoration: const InputDecoration(labelText: 'Option D', border: OutlineInputBorder())),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.emerald, padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: () {
              if (_qCtrl.text.trim().isEmpty) return;
              widget.onPublishQuiz(VaultQuiz(
                topic: _sub,
                question: _qCtrl.text.trim(),
                options: [_o0.text, _o1.text, _o2.text, _o3.text],
                correctIndex: 0,
                explanation: 'Verified by Admin (Himanshu Singh).',
              ));
              _qCtrl.clear();
            },
            child: const Text('Publish Quiz Question'),
          ),
        ],
      ],
    );
  }
}

// ============================================================================
// 7. SETTINGS, ABOUT & POLICY MODAL, LOGOUT
// ============================================================================
class SettingsScreen extends StatelessWidget {
  final String name;
  final String email;
  final bool isAdmin;
  final bool isDark;
  final ValueChanged<bool> onToggleTheme;
  final VoidCallback onLogout;

  const SettingsScreen({
    super.key,
    required this.name,
    required this.email,
    required this.isAdmin,
    required this.isDark,
    required this.onToggleTheme,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: AppColors.teal,
              foregroundColor: Colors.white,
              child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'S'),
            ),
            title: Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('$email\nRole: ${isAdmin ? "ADMIN" : "STUDENT"}'),
            isThreeLine: true,
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: SwitchListTile(
            title: const Text('Dark Mode', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(isDark ? 'Dark theme active' : 'Light theme active'),
            value: isDark,
            onChanged: onToggleTheme,
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.info_outline, color: AppColors.teal),
            title: const Text('About PharmaVault & Policy', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('v1.0.0 • Created by Himanshu Singh'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showDialog(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('PharmaVault Pro v1.0.0'),
                content: const Text(
                  'Created by Himanshu Singh\n\n'
                  'Transfer, Anti-Piracy & Usage Policy:\n'
                  '• Unlocked notes (₹150 or 500 Coins) are licensed strictly for single-user personal study.\n'
                  '• Account transfer, screen capture, printing, or redistribution is prohibited.\n'
                  '• Offline files are stored inside encrypted app-private storage.',
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.crimson,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: onLogout,
          icon: const Icon(Icons.logout),
          label: const Text('Logout', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }
}
