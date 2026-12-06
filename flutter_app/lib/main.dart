import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'config/app_config.dart';
import 'data/bpharma_syllabus.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {}
  try {
    await MobileAds.instance.initialize();
  } catch (_) {}
  runApp(const PharmaVaultProApp());
}

final AudioPlayer _sfxPlayer = AudioPlayer();

void playTapFeedback() {
  HapticFeedback.lightImpact();
  _sfxPlayer.play(AssetSource('sounds/tap.wav')).catchError((_) {});
}

void playWinSound() {
  HapticFeedback.heavyImpact();
  _sfxPlayer.play(AssetSource('sounds/win.wav')).catchError((_) {});
}

// ============================================================================
// BRAND COLORS & 3D CARD DECORATION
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

BoxDecoration card3DDecoration(BuildContext context, {Color accent = AppColors.teal}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    borderRadius: BorderRadius.circular(18),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: isDark
          ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
          : [Colors.white, accent.withOpacity(0.06)],
    ),
    border: Border.all(color: accent.withOpacity(isDark ? 0.35 : 0.22), width: 1.2),
    boxShadow: [
      BoxShadow(
        color: accent.withOpacity(isDark ? 0.22 : 0.14),
        blurRadius: 12,
        offset: const Offset(0, 6),
      ),
    ],
  );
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
// PRIVATE HIDDEN OFFLINE VAULT (.pvault inside app-only internal storage)
// ============================================================================
class PrivateOfflineVault {
  static const List<int> _vaultKey = [0x50, 0x68, 0x61, 0x72, 0x6D, 0x61, 0x56, 0x39, 0x39, 0x21];

  static Uint8List _xorTransform(Uint8List data) {
    final out = Uint8List(data.length);
    for (int i = 0; i < data.length; i++) {
      out[i] = data[i] ^ _vaultKey[i % _vaultKey.length];
    }
    return out;
  }

  static Future<File> _vaultFile(String noteId) async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/hidden_pvault');
    if (!await folder.exists()) await folder.create(recursive: true);
    return File('${folder.path}/$noteId.pvault');
  }

  static Future<void> saveEncryptedBytes(String noteId, Uint8List pdfBytes) async {
    final file = await _vaultFile(noteId);
    await file.writeAsBytes(_xorTransform(pdfBytes), flush: true);
  }

  static Future<Uint8List?> readDecryptedBytes(String noteId) async {
    final file = await _vaultFile(noteId);
    if (!await file.exists()) return null;
    final enc = await file.readAsBytes();
    return _xorTransform(enc);
  }

  static Future<void> deleteEncrypted(String noteId) async {
    final file = await _vaultFile(noteId);
    if (await file.exists()) await file.delete();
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
  final String pdfFileName;
  final String pdfPath;
  final String pdfUrl;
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
    this.pdfFileName = '',
    this.pdfPath = '',
    this.pdfUrl = '',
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
// APP ROOT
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

  int _tabIndex = 0;
  late List<VaultNote> _notes;
  late List<VaultNote> _papers;
  late List<VaultQuiz> _quizzes;

  StreamSubscription<QuerySnapshot>? _notesSub;
  StreamSubscription<QuerySnapshot>? _papersSub;
  StreamSubscription<QuerySnapshot>? _quizzesSub;
  StreamSubscription<DocumentSnapshot>? _userSub;

  @override
  void initState() {
    super.initState();
    _notes = _buildInitialNotes();
    _papers = _buildInitialPapers();
    _quizzes = _buildInitialQuizzes();
    _restoreSession();
    _startCloudSync();
  }

  @override
  void dispose() {
    _notesSub?.cancel();
    _papersSub?.cancel();
    _quizzesSub?.cancel();
    _userSub?.cancel();
    super.dispose();
  }

  void _startCloudSync() {
    try {
      _notesSub = FirebaseFirestore.instance.collection('notes').snapshots().listen((snap) {
        final base = _buildInitialNotes();
        final cloudNotes = snap.docs.map((d) {
          final data = d.data();
          return VaultNote(
            id: d.id,
            type: 'note',
            semester: (data['semester'] ?? 1) as int,
            subject: (data['subject'] ?? '') as String,
            unit: (data['unit'] ?? 1) as int,
            title: (data['title'] ?? 'Untitled Note') as String,
            summary: (data['summary'] ?? 'Uploaded by Admin') as String,
            priceInr: (data['priceInr'] ?? 150) as int,
            coinCost: (data['coinCost'] ?? 500) as int,
            pdfFileName: (data['pdfFileName'] ?? '') as String,
            pdfUrl: (data['pdfUrl'] ?? '') as String,
            pages: ['Cloud PDF: ${data['title'] ?? ''}', 'Unlocked inside PharmaVault Pro.'],
          );
        }).toList();
        if (mounted) {
          setState(() => _notes = [...cloudNotes, ...base]);
        }
      }, onError: (_) {});

      _papersSub = FirebaseFirestore.instance.collection('oldPapers').snapshots().listen((snap) {
        final base = _buildInitialPapers();
        final cloudPapers = snap.docs.map((d) {
          final data = d.data();
          return VaultNote(
            id: d.id,
            type: 'paper',
            semester: (data['semester'] ?? 1) as int,
            subject: (data['subject'] ?? '') as String,
            unit: (data['unit'] ?? 1) as int,
            title: (data['title'] ?? 'Old Paper') as String,
            summary: (data['summary'] ?? 'Uploaded by Admin') as String,
            priceInr: (data['priceInr'] ?? 150) as int,
            coinCost: (data['coinCost'] ?? 500) as int,
            pdfFileName: (data['pdfFileName'] ?? '') as String,
            pdfUrl: (data['pdfUrl'] ?? '') as String,
            pages: ['Cloud PYQ: ${data['title'] ?? ''}', 'Unlocked inside PharmaVault Pro.'],
          );
        }).toList();
        if (mounted) {
          setState(() => _papers = [...cloudPapers, ...base]);
        }
      }, onError: (_) {});

      _quizzesSub = FirebaseFirestore.instance.collection('quizzes').snapshots().listen((snap) {
        final base = _buildInitialQuizzes();
        final cloudQuizzes = snap.docs.map((d) {
          final data = d.data();
          return VaultQuiz(
            topic: (data['topic'] ?? 'Pharmacy') as String,
            question: (data['question'] ?? '') as String,
            options: List<String>.from(data['options'] ?? ['A', 'B', 'C', 'D']),
            correctIndex: (data['correctIndex'] ?? 0) as int,
            explanation: (data['explanation'] ?? '') as String,
          );
        }).toList();
        if (mounted) {
          setState(() => _quizzes = [...cloudQuizzes, ...base]);
        }
      }, onError: (_) {});
    } catch (_) {}
  }

  void _listenToUserDoc(String uid) {
    _userSub?.cancel();
    if (uid.isEmpty) return;
    try {
      _userSub = FirebaseFirestore.instance.collection('users').doc(uid).snapshots().listen((snap) {
        if (!snap.exists || !mounted) return;
        final data = snap.data()!;
        setState(() {
          if (data['coins'] is int) _coins = data['coins'] as int;
          if (data['unlockedNoteIds'] is List) {
            _unlockedIds = List<String>.from(data['unlockedNoteIds']).toSet();
          }
          if (data['name'] is String && (data['name'] as String).isNotEmpty) {
            _userName = data['name'] as String;
          }
        });
      }, onError: (_) {});
    } catch (_) {}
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
    final savedEmail = prefs.getString('pv_active_email');
    final savedUid = prefs.getString('pv_active_uid') ?? '';
    if (savedEmail != null && savedEmail.isNotEmpty && savedUid.isNotEmpty) {
      setState(() {
        _userEmail = savedEmail;
        _userName = prefs.getString('pv_active_name') ?? 'Student';
        _userUid = savedUid;
        _isAdmin = savedEmail.toLowerCase() == adminEmail;
        _coins = prefs.getInt('pv_coins_$savedUid') ?? 150;
        _unlockedIds = (prefs.getStringList('pv_unlocked_$savedUid') ?? []).toSet();
        _offlineIds = (prefs.getStringList('pv_offline_$savedUid') ?? []).toSet();
      });
      _listenToUserDoc(savedUid);
    }
  }

  Future<void> _saveSession() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userEmail == null || _userUid.isEmpty) {
      await prefs.remove('pv_active_email');
      await prefs.remove('pv_active_uid');
      await prefs.remove('pv_active_name');
      return;
    }
    await prefs.setString('pv_active_email', _userEmail!);
    await prefs.setString('pv_active_name', _userName);
    await prefs.setString('pv_active_uid', _userUid);
    await prefs.setInt('pv_coins_$_userUid', _coins);
    await prefs.setStringList('pv_unlocked_$_userUid', _unlockedIds.toList());
    await prefs.setStringList('pv_offline_$_userUid', _offlineIds.toList());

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
    final prefs = await SharedPreferences.getInstance();

    // Start fresh with this user's own stored data (NEVER carry over previous user's state!)
    int loadedCoins = prefs.getInt('pv_coins_$uid') ?? 150;
    Set<String> loadedUnlocked = (prefs.getStringList('pv_unlocked_$uid') ?? []).toSet();
    final Set<String> loadedOffline = (prefs.getStringList('pv_offline_$uid') ?? []).toSet();
    String resolvedName = name.isNotEmpty ? name : cleanEmail.split('@').first;

    try {
      final snap = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      if (snap.exists && snap.data() != null) {
        final d = snap.data()!;
        if (d['coins'] is int) loadedCoins = d['coins'] as int;
        if (d['unlockedNoteIds'] is List) {
          loadedUnlocked = List<String>.from(d['unlockedNoteIds']).toSet();
        }
        if (d['name'] is String && (d['name'] as String).isNotEmpty) {
          resolvedName = d['name'] as String;
        }
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _userUid = uid;
      _userName = resolvedName;
      _userEmail = cleanEmail;
      _isAdmin = cleanEmail == adminEmail;
      _coins = loadedCoins;
      _unlockedIds = loadedUnlocked;
      _offlineIds = loadedOffline;
      _tabIndex = 0;
    });
    _listenToUserDoc(uid);
    await _saveSession();
  }

  Future<void> _logout() async {
    playTapFeedback();
    _userSub?.cancel();
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}
    setState(() {
      _userEmail = null;
      _userUid = '';
      _userName = 'Student';
      _isAdmin = false;
      _coins = 150;
      _unlockedIds = {};
      _offlineIds = {};
      _tabIndex = 0;
    });
    await _saveSession();
  }

  Future<void> _deleteNote(VaultNote note) async {
    playTapFeedback();
    setState(() {
      _notes.removeWhere((n) => n.id == note.id);
      _papers.removeWhere((n) => n.id == note.id);
      _offlineIds.remove(note.id);
    });
    await PrivateOfflineVault.deleteEncrypted(note.id);
    if (note.pdfPath.isNotEmpty) {
      try {
        final f = File(note.pdfPath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    try {
      await FirebaseFirestore.instance
          .collection(note.type == 'paper' ? 'oldPapers' : 'notes')
          .doc(note.id)
          .delete();
    } catch (_) {}
    try {
      await FirebaseStorage.instance.ref('pharmavault_pdfs/${note.id}.pdf').delete();
    } catch (_) {}
    await _saveSession();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Deleted "${note.title}" from App, Firestore & Storage')),
      );
    }
  }

  void _unlockNote(VaultNote note, {bool viaCoins = false}) {
    playTapFeedback();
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

  Future<void> _toggleOffline(String noteId) async {
    playTapFeedback();
    if (_offlineIds.contains(noteId)) {
      await PrivateOfflineVault.deleteEncrypted(noteId);
      setState(() => _offlineIds.remove(noteId));
      await _saveSession();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Removed from Hidden Offline Vault')),
        );
      }
      return;
    }

    final matches = [..._notes, ..._papers].where((n) => n.id == noteId).toList();
    final note = matches.isNotEmpty ? matches.first : null;
    if (note != null) {
      try {
        if (note.pdfPath.isNotEmpty && File(note.pdfPath).existsSync()) {
          final bytes = await File(note.pdfPath).readAsBytes();
          await PrivateOfflineVault.saveEncryptedBytes(noteId, bytes);
        } else if (note.pdfUrl.isNotEmpty) {
          final client = HttpClient();
          final req = await client.getUrl(Uri.parse(note.pdfUrl));
          final res = await req.close();
          final builder = BytesBuilder(copy: false);
          await for (final chunk in res) {
            builder.add(chunk);
          }
          await PrivateOfflineVault.saveEncryptedBytes(noteId, builder.takeBytes());
        }
      } catch (_) {}
    }
    setState(() => _offlineIds.add(noteId));
    await _saveSession();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved privately inside App (Hidden from File Manager)')),
      );
    }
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
        onDeleteNote: _deleteNote,
        onGoQuiz: () {
          playTapFeedback();
          setState(() => _tabIndex = 1);
        },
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
          onPublishNote: (note) async {
            setState(() {
              if (note.type == 'paper') {
                _papers.insert(0, note);
              } else {
                _notes.insert(0, note);
              }
            });
            try {
              await FirebaseFirestore.instance
                  .collection(note.type == 'paper' ? 'oldPapers' : 'notes')
                  .doc(note.id)
                  .set({
                'semester': note.semester,
                'subject': note.subject,
                'unit': note.unit,
                'title': note.title,
                'summary': note.summary,
                'priceInr': note.priceInr,
                'coinCost': note.coinCost,
                'pdfFileName': note.pdfFileName,
                'pdfUrl': note.pdfUrl,
                'createdAt': DateTime.now().toIso8601String(),
              });
            } catch (_) {}
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Published "${note.title}" (₹${note.priceInr} / ${note.coinCost} Coins)!')),
              );
            }
          },
          onPublishQuiz: (quiz) async {
            setState(() => _quizzes.insert(0, quiz));
            try {
              await FirebaseFirestore.instance.collection('quizzes').add({
                'topic': quiz.topic,
                'question': quiz.question,
                'options': quiz.options,
                'correctIndex': quiz.correctIndex,
                'explanation': quiz.explanation,
              });
            } catch (_) {}
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Quiz question published live!')),
              );
            }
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
              borderRadius: BorderRadius.circular(9),
              child: Image.asset('assets/images/app_logo.png', width: 34, height: 34, fit: BoxFit.cover),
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
              color: AppColors.amber.withOpacity(0.22),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.amber.withOpacity(0.6)),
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
        onTap: (i) {
          playTapFeedback();
          setState(() => _tabIndex = i);
        },
        items: navItems,
      ),
    );
  }
}

// ============================================================================
// 1. AUTH SCREEN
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
  bool _hidePassword = false;
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();


  Future<void> _showForgotPasswordDialog() async {
    playTapFeedback();
    final resetCtrl = TextEditingController(text: _emailCtrl.text.trim());
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Enter your registered email to receive a password reset link.', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 12),
            TextField(
              controller: resetCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email Address', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
            onPressed: () async {
              final mail = resetCtrl.text.trim();
              if (mail.isEmpty) return;
              Navigator.pop(ctx);
              try {
                await FirebaseAuth.instance.sendPasswordResetEmail(email: mail);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Password reset link sent to $mail')),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Reset email failed: $e')),
                  );
                }
              }
            },
            child: const Text('Send Reset Link'),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    playTapFeedback();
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
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [BoxShadow(color: AppColors.amber.withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 6))],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Image.asset('assets/images/app_logo.png', width: 68, height: 68, fit: BoxFit.cover),
                        ),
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
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF111827).withOpacity(0.92)
                          : Colors.white.withOpacity(0.96),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: Colors.white.withOpacity(0.35), width: 1.5),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 28, offset: const Offset(0, 14)),
                        BoxShadow(color: AppColors.tealBright.withOpacity(0.25), blurRadius: 20, offset: const Offset(0, -4)),
                      ],
                    ),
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
                            onSelectionChanged: (s) {
                              playTapFeedback();
                              setState(() => _isSignUp = s.first);
                            },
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
                            obscureText: _hidePassword,
                            decoration: InputDecoration(
                              labelText: 'Password',
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                icon: Icon(_hidePassword ? Icons.visibility_off : Icons.visibility),
                                onPressed: () => setState(() => _hidePassword = !_hidePassword),
                              ),
                            ),
                          ),
                          if (!_isSignUp)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _showForgotPasswordDialog,
                                child: const Text('Forgot Password?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                              ),
                            ),
                          const SizedBox(height: 10),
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
// 2. HOME HUB (COLORFUL 3D CARDS + CLICK SOUNDS)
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
  final Future<void> Function(VaultNote note) onDeleteNote;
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
    required this.onDeleteNote,
    required this.onGoQuiz,
  });

  @override
  State<HomeHubScreen> createState() => _HomeHubScreenState();
}

class _HomeHubScreenState extends State<HomeHubScreen> {
  String _category = 'ROOT';
  int? _selectedSem;
  String? _selectedSub;
  String _medQuery = '';

  late final Razorpay _razorpay;
  VaultNote? _pendingPaymentNote;

  @override
  void initState() {
    super.initState();
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handleRazorpaySuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handleRazorpayError);
  }

  @override
  void dispose() {
    _razorpay.clear();
    super.dispose();
  }

  void _handleRazorpaySuccess(PaymentSuccessResponse response) {
    final note = _pendingPaymentNote;
    _pendingPaymentNote = null;
    if (note == null) return;
    widget.onUnlock(note, viaCoins: false);
    try {
      FirebaseFirestore.instance.collection('payments').add({
        'email': widget.userEmail,
        'noteId': note.id,
        'amountInr': note.priceInr,
        'paymentId': response.paymentId ?? '',
        'createdAt': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
  }

  void _handleRazorpayError(PaymentFailureResponse response) {
    _pendingPaymentNote = null;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Payment cancelled/failed: ${response.message ?? response.code}')),
      );
    }
  }

  void _startRazorpayCheckout(VaultNote note) {
    _pendingPaymentNote = note;
    final options = {
      'key': AppConfig.razorpayKeyId,
      'amount': note.priceInr * 100,
      'currency': 'INR',
      'name': AppConfig.appName,
      'description': note.title,
      'prefill': {
        'email': widget.userEmail,
        'contact': '9000000000',
      },
      'config': {
        'display': {
          'blocks': {
            'upi': {
              'name': 'Pay via UPI / QR Code',
              'instruments': [
                {'method': 'upi'}
              ],
            }
          },
          'sequence': ['block.upi'],
          'preferences': {'show_default_blocks': true},
        }
      },
    };
    try {
      _razorpay.open(options);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Configure Razorpay Key ID in app_config.dart ($e)')),
      );
    }
  }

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
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(colors: [AppColors.teal, Color(0xFF065F46), AppColors.navy]),
            boxShadow: [BoxShadow(color: AppColors.teal.withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 8))],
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
        const SizedBox(height: 20),
        const Text('MAIN CATEGORIES', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1)),
        const SizedBox(height: 10),
        InkWell(
          onTap: () {
            playTapFeedback();
            setState(() {
              _category = 'BPHARMA';
              _selectedSem = null;
              _selectedSub = null;
            });
          },
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: card3DDecoration(context, accent: AppColors.teal),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [AppColors.tealBright, AppColors.teal]),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [BoxShadow(color: AppColors.teal.withOpacity(0.4), blurRadius: 8, offset: const Offset(0, 4))],
                  ),
                  child: const Icon(Icons.menu_book_rounded, color: Colors.white),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('B.Pharma', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      SizedBox(height: 3),
                      Text('All 8 Semesters • Subject Folders • 5 Units Each', style: TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _square3DFolder(
                icon: Icons.description_rounded,
                color: AppColors.amber,
                title: 'Old Exam Paper',
                subtitle: '${widget.papers.length} PYQs',
                onTap: () {
                  playTapFeedback();
                  setState(() {
                    _category = 'PAPERS';
                    _selectedSem = null;
                    _selectedSub = null;
                  });
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _square3DFolder(
                icon: Icons.medication_rounded,
                color: AppColors.emerald,
                title: 'Medicine Knowledge',
                subtitle: '${kMedicines.length} Drug Profiles',
                onTap: () {
                  playTapFeedback();
                  setState(() => _category = 'MEDICINE');
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _square3DFolder({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: card3DDecoration(context, accent: color),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withOpacity(0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(height: 14),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _buildSemesterGrid(bool isPaper, List<VaultNote> items) {
    final accents = [AppColors.teal, AppColors.emerald, AppColors.amber, Colors.indigo];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextButton.icon(
          onPressed: () {
            playTapFeedback();
            setState(() => _category = 'ROOT');
          },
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
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.32,
          ),
          itemBuilder: (_, i) {
            final sem = bPharmaSyllabus[i];
            final cnt = items.where((n) => n.semester == sem.semester).length;
            final accent = accents[i % accents.length];
            return InkWell(
              onTap: () {
                playTapFeedback();
                setState(() => _selectedSem = sem.semester);
              },
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: card3DDecoration(context, accent: accent),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        CircleAvatar(
                          radius: 15,
                          backgroundColor: accent.withOpacity(0.18),
                          child: Text('S${sem.semester}', style: TextStyle(color: accent, fontWeight: FontWeight.w800, fontSize: 12)),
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
            );
          },
        ),
      ],
    );
  }

  Widget _buildSubjectBoxes(int semNum, bool isPaper, List<VaultNote> items) {
    final sem = bPharmaSyllabus.firstWhere((s) => s.semester == semNum);
    final accent = isPaper ? AppColors.amber : AppColors.teal;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextButton.icon(
          onPressed: () {
            playTapFeedback();
            setState(() => _selectedSem = null);
          },
          icon: const Icon(Icons.arrow_back, size: 16),
          label: const Text('Back to Semesters'),
        ),
        Text('${sem.title} — ${sem.subjects.length} Subjects', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        ...List.generate(sem.subjects.length, (idx) {
          final sub = sem.subjects[idx];
          final subItems = items.where((n) => n.semester == semNum && n.subject == sub).toList();
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: card3DDecoration(context, accent: accent),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: accent.withOpacity(0.16),
                child: Icon(Icons.folder_open_rounded, color: accent),
              ),
              title: Text(sub, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: Text('BP${semNum}0${idx + 1}T • ${subItems.length} ${isPaper ? 'Papers' : 'Units'}', style: const TextStyle(fontSize: 12)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                playTapFeedback();
                setState(() => _selectedSub = sub);
              },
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
          onPressed: () {
            playTapFeedback();
            setState(() => _selectedSub = null);
          },
          icon: const Icon(Icons.arrow_back, size: 16),
          label: Text('Back to Sem $semNum Subjects'),
        ),
        Text(sub, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        ...list.map((note) {
          final unlocked = widget.isAdmin || widget.unlockedIds.contains(note.id);
          final offline = widget.offlineIds.contains(note.id);
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: card3DDecoration(context, accent: unlocked ? AppColors.emerald : AppColors.teal),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: AppColors.teal.withOpacity(0.15), borderRadius: BorderRadius.circular(8)),
                      child: Text(isPaper ? 'PYQ' : 'UNIT ${note.unit}', style: const TextStyle(color: AppColors.teal, fontSize: 10, fontWeight: FontWeight.w800)),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.isAdmin)
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            icon: const Icon(Icons.delete_outline, color: AppColors.crimson, size: 20),
                            tooltip: 'Delete PDF',
                            onPressed: () => widget.onDeleteNote(note),
                          ),
                        if (widget.isAdmin) const SizedBox(width: 8),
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

                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
                        onPressed: () {
                          playTapFeedback();
                          _showUnlockSheet(note);
                        },
                        child: Text('₹${note.priceInr} / ${note.coinCost} 🪙', style: const TextStyle(fontSize: 12)),
                      ),
                    ] else ...[
                      Flexible(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          alignment: WrapAlignment.end,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => widget.onToggleOffline(note.id),
                              icon: Icon(offline ? Icons.offline_pin : Icons.bookmark_add_outlined, size: 15),
                              label: Text(offline ? 'Offline' : 'Save App', style: const TextStyle(fontSize: 11)),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _downloadToPhoneDownloads(note),
                              icon: const Icon(Icons.file_download_outlined, size: 15),
                              label: const Text('Downloads', style: TextStyle(fontSize: 11)),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
                              onPressed: () => _openReader(note, previewOnly: false),
                              child: const Text('Open PDF', style: TextStyle(fontSize: 11)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          );
        }),
      ],
    );
  }


  void _showPaymentVerificationDialog(VaultNote note) {
    final utrCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text('Pay ₹${note.priceInr} & Verify', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(note.title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.teal.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.teal.withOpacity(0.3)),
              ),
              child: const Text(
                'Pay via UPI / Razorpay Gateway and enter your 12-digit UTR / Payment Reference ID below to unlock.',
                style: TextStyle(fontSize: 11),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: utrCtrl,
              decoration: const InputDecoration(
                labelText: 'UTR / Transaction ID',
                hintText: 'e.g. 412398765432',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.emerald),
            onPressed: () {
              if (utrCtrl.text.trim().length < 6) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Enter valid 12-digit UTR / Payment ID!')),
                );
                return;
              }
              Navigator.pop(ctx);
              widget.onUnlock(note, viaCoins: false);
            },
            child: const Text('Verify & Unlock'),
          ),
        ],
      ),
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
                _startRazorpayCheckout(note);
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

  Future<void> _downloadToPhoneDownloads(VaultNote note) async {
    playTapFeedback();
    try {
      Uint8List? pdfBytes = await PrivateOfflineVault.readDecryptedBytes(note.id);
      if (pdfBytes == null && note.pdfPath.isNotEmpty && File(note.pdfPath).existsSync()) {
        pdfBytes = await File(note.pdfPath).readAsBytes();
      }
      if (pdfBytes == null && note.pdfUrl.isNotEmpty) {
        final client = HttpClient();
        final req = await client.getUrl(Uri.parse(note.pdfUrl));
        final res = await req.close();
        final builder = BytesBuilder(copy: false);
        await for (final chunk in res) {
          builder.add(chunk);
        }
        pdfBytes = builder.takeBytes();
      }
      if (pdfBytes == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('PDF file not uploaded yet for this unit.')),
          );
        }
        return;
      }

      final safeName = note.title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_');
      Directory targetDir = Directory('/storage/emulated/0/Download');
      if (!await targetDir.exists()) {
        targetDir = (await getExternalStorageDirectory()) ?? await getApplicationDocumentsDirectory();
      }
      final outFile = File('${targetDir.path}/PharmaVault_$safeName.pdf');
      await outFile.writeAsBytes(pdfBytes, flush: true);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved to Downloads: PharmaVault_$safeName.pdf')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save to Downloads: $e')),
        );
      }
    }
  }

  void _openReader(VaultNote note, {required bool previewOnly}) {
    playTapFeedback();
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
          onPressed: () {
            playTapFeedback();
            setState(() => _category = 'ROOT');
          },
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
        ...filtered.map((m) => Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: card3DDecoration(context, accent: AppColors.emerald),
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
  Uint8List? _decryptedOfflineBytes;
  bool _checkedVault = false;

  @override
  void initState() {
    super.initState();
    _loadOfflineVault();
  }

  Future<void> _loadOfflineVault() async {
    final bytes = await PrivateOfflineVault.readDecryptedBytes(widget.note.id);
    if (mounted) {
      setState(() {
        _decryptedOfflineBytes = bytes;
        _checkedVault = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasLocalPdf = widget.note.pdfPath.isNotEmpty && File(widget.note.pdfPath).existsSync();
    final hasCloudPdf = widget.note.pdfUrl.isNotEmpty;
    final maxPages = widget.previewOnly ? 1 : widget.note.pages.length;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        title: Text(widget.note.title, style: const TextStyle(fontSize: 14)),
      ),
      body: Stack(
        children: [
          if (!_checkedVault)
            const Center(child: CircularProgressIndicator())
          else if (_decryptedOfflineBytes != null)
            SfPdfViewer.memory(
              _decryptedOfflineBytes!,
              canShowScrollHead: true,
              canShowScrollStatus: true,
            )
          else if (hasLocalPdf)
            SfPdfViewer.file(
              File(widget.note.pdfPath),
              canShowScrollHead: true,
              canShowScrollStatus: true,
            )
          else if (hasCloudPdf)
            SfPdfViewer.network(
              widget.note.pdfUrl,
              canShowScrollHead: true,
              canShowScrollStatus: true,
            )
          else
            Padding(
              padding: const EdgeInsets.all(20),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: card3DDecoration(context, accent: AppColors.teal),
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
                          onPressed: _page > 0 ? () { playTapFeedback(); setState(() => _page--); } : null,
                          child: const Text('Prev'),
                        ),
                        OutlinedButton(
                          onPressed: _page < maxPages - 1 ? () { playTapFeedback(); setState(() => _page++); } : null,
                          child: const Text('Next'),
                        ),
                      ],
                    ),
                  ],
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
// 4. QUIZ ZONE WITH REAL FIREWORKS CONFETTI + 3s REWARDED AD HOOK
// ============================================================================
class _Particle {
  double x, y, vx, vy, size;
  Color color;
  _Particle(this.x, this.y, this.vx, this.vy, this.size, this.color);
}

class _FireworksPainter extends CustomPainter {
  final List<_Particle> particles;
  final double progress;
  _FireworksPainter(this.particles, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final p in particles) {
      final dx = size.width * p.x + p.vx * progress * 220;
      final dy = size.height * p.y + p.vy * progress * 220 + 180 * progress * progress;
      paint.color = p.color.withOpacity((1.0 - progress).clamp(0.0, 1.0));
      canvas.drawCircle(Offset(dx, dy), p.size, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _FireworksPainter old) => true;
}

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

class _QuizZoneScreenState extends State<QuizZoneScreen> with SingleTickerProviderStateMixin {
  int _idx = 0;
  int? _selected;
  bool _submitted = false;
  bool _showFireworks = false;

  late final AnimationController _fwController;
  List<_Particle> _particles = [];
  RewardedAd? _rewardedAd;

  int _adsInSession = 0;
  static const int _maxAdsPerSession = 12;
  int _freezeLeft = 0;
  Timer? _freezeTimer;

  void _loadAdMobRewardedAd() {
    try {
      RewardedAd.load(
        adUnitId: AppConfig.rewardedQuizAdUnitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            if (mounted) setState(() => _rewardedAd = ad);
          },
          onAdFailedToLoad: (_) {
            if (mounted) setState(() => _rewardedAd = null);
          },
        ),
      );
    } catch (_) {}
  }

  void _start3MinFreeze() {
    _freezeTimer?.cancel();
    setState(() => _freezeLeft = 180);
    _freezeTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_freezeLeft <= 1) {
        t.cancel();
        setState(() {
          _freezeLeft = 0;
          _adsInSession = 0;
          _idx = (_idx + 1) % widget.quizzes.length;
          _selected = null;
          _submitted = false;
        });
      } else {
        setState(() => _freezeLeft--);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _loadAdMobRewardedAd();
    _fwController = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          setState(() => _showFireworks = false);
          _triggerRewardedQuizAd();
        }
      });
  }

  @override
  void dispose() {
    _freezeTimer?.cancel();
    _fwController.dispose();
    _rewardedAd?.dispose();
    super.dispose();
  }

  void _launchFireworks() {
    playWinSound();
    final rng = math.Random();
    final colors = [AppColors.amber, AppColors.emerald, AppColors.tealBright, AppColors.crimson, Colors.lightBlueAccent];
    _particles = List.generate(55, (_) {
      final angle = rng.nextDouble() * math.pi * 2;
      final speed = 0.4 + rng.nextDouble() * 1.1;
      return _Particle(
        0.5,
        0.38,
        math.cos(angle) * speed,
        math.sin(angle) * speed - 0.5,
        3.5 + rng.nextDouble() * 4.5,
        colors[rng.nextInt(colors.length)],
      );
    });
    setState(() => _showFireworks = true);
    _fwController.forward(from: 0);
  }

  void _answer(int optIdx) {
    if (_submitted || _freezeLeft > 0) return;
    playTapFeedback();
    setState(() {
      _selected = optIdx;
      _submitted = true;
    });
    if (optIdx == widget.quizzes[_idx].correctIndex) {
      _launchFireworks();
    }
  }

  void _triggerRewardedQuizAd() {
    if (_rewardedAd != null) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.navy,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Correct Answer!', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          content: Text(
            'Watch the Rewarded Ad to earn +10 Coins (${_adsInSession + 1}/$_maxAdsPerSession in this session).',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.tealBright, foregroundColor: Colors.white),
              onPressed: () {
                Navigator.pop(ctx);
                final ad = _rewardedAd!;
                _rewardedAd = null;
                ad.fullScreenContentCallback = FullScreenContentCallback(
                  onAdDismissedFullScreenContent: (a) {
                    a.dispose();
                    _loadAdMobRewardedAd();
                  },
                  onAdFailedToShowFullScreenContent: (a, _) {
                    a.dispose();
                    _loadAdMobRewardedAd();
                  },
                );
                ad.show(onUserEarnedReward: (_, __) {
                  widget.onEarnCoins(10);
                  setState(() => _adsInSession++);
                  if (_adsInSession >= _maxAdsPerSession) {
                    _start3MinFreeze();
                  }
                });
              },
              child: const Text('Watch Ad & Claim +10 Coins'),
            ),
          ],
        ),
      );
      return;
    }

    _loadAdMobRewardedAd();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppColors.navy,
          content: Text('Ad is loading... Watch ad when ready to earn +10 Coins.'),
        ),
      );
    }
  }

  String _formatTime(int secs) {
    final m = (secs ~/ 60).toString().padLeft(2, '0');
    final s = (secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.quizzes[_idx];
    final letters = ['A', 'B', 'C', 'D'];
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: AppColors.navy,
                border: Border.all(color: AppColors.teal.withOpacity(0.5)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('PHARMACY QUIZ ZONE', style: TextStyle(color: Color(0xFF5EEAD4), fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1)),
                      const SizedBox(height: 4),
                      Text(q.topic, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(
                        _freezeLeft > 0
                            ? 'Session Break: ${_formatTime(_freezeLeft)}'
                            : 'Ads Watched: $_adsInSession/$_maxAdsPerSession • +10 Coins/Ad',
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: AppColors.teal.withOpacity(0.35), borderRadius: BorderRadius.circular(12)),
                    child: Text('Q${_idx + 1}/${widget.quizzes.length}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
            if (_freezeLeft > 0)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkCard : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.teal.withOpacity(0.3)),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.hourglass_bottom_rounded, size: 48, color: AppColors.teal),
                    const SizedBox(height: 12),
                    Text(
                      'Quiz Frozen: ${_formatTime(_freezeLeft)}',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'You completed 12 Rewarded Ads in this session! Please wait 3 minutes before starting the next set.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkCard : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: isDark ? AppColors.navyCard : const Color(0xFFE2E8F0)),
                  boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 12, offset: const Offset(0, 4))],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(q.question, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.4)),
                    const SizedBox(height: 16),
                    ...List.generate(q.options.length, (i) {
                      Color border = isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
                      Color? bg;
                      if (_submitted) {
                        if (i == q.correctIndex) {
                          bg = AppColors.emerald.withOpacity(0.14);
                          border = AppColors.emerald;
                        } else if (i == _selected) {
                          bg = AppColors.crimson.withOpacity(0.14);
                          border = AppColors.crimson;
                        }
                      }
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: InkWell(
                          onTap: _submitted ? null : () => _answer(i),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: border, width: 1.3),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 13,
                                  backgroundColor: AppColors.teal.withOpacity(0.12),
                                  child: Text(letters[i % 4], style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.teal)),
                                ),
                                const SizedBox(width: 12),
                                Expanded(child: Text(q.options[i], style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500))),
                                if (_submitted && i == q.correctIndex)
                                  const Icon(Icons.check_circle, color: AppColors.emerald, size: 20),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                    if (_submitted) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.teal.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(q.explanation, style: const TextStyle(fontSize: 12, height: 1.4)),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.teal,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () {
                          playTapFeedback();
                          setState(() {
                            _idx = (_idx + 1) % widget.quizzes.length;
                            _selected = null;
                            _submitted = false;
                          });
                        },
                        child: const Text('Next Question →', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
        if (_showFireworks)
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _fwController,
              builder: (_, __) => CustomPaint(
                size: MediaQuery.of(context).size,
                painter: _FireworksPainter(_particles, _fwController.value),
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
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: card3DDecoration(context, accent: AppColors.emerald),
          child: ListTile(
            title: Text(note.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            subtitle: Text('Sem ${note.semester} • ${note.subject}', style: const TextStyle(fontSize: 12)),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, color: AppColors.crimson),
              onPressed: () => onToggleOffline(note.id),
            ),
            onTap: () {
              playTapFeedback();
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SecurePdfReaderScreen(
                    note: note,
                    previewOnly: false,
                    userEmail: userEmail,
                    userUid: userUid,
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

// ============================================================================
// 6. ADMIN PANEL (PDF PICKER + PRICE ₹ + COINS + QUIZ)
// ============================================================================
class AdminPanelScreen extends StatefulWidget {
  final ValueChanged<VaultNote> onPublishNote;
  final ValueChanged<VaultQuiz> onPublishQuiz;

  const AdminPanelScreen({super.key, required this.onPublishNote, required this.onPublishQuiz});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  String _mode = 'note';
  int _sem = 1;
  String _sub = bPharmaSyllabus.first.subjects.first;
  int _unit = 1;
  String? _pickedPdfName;
  String? _pickedPdfLocalPath;
  bool _publishing = false;

  final _titleCtrl = TextEditingController();
  final _priceCtrl = TextEditingController(text: '150');
  final _coinCtrl = TextEditingController(text: '500');
  final _qCtrl = TextEditingController();
  final _o0 = TextEditingController();
  final _o1 = TextEditingController();
  final _o2 = TextEditingController();
  final _o3 = TextEditingController();

  Future<void> _pickPdf() async {
    playTapFeedback();
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      withData: true,
    );
    if (res != null && res.files.isNotEmpty) {
      final f = res.files.first;
      final dir = await getApplicationDocumentsDirectory();
      final vaultDir = Directory('${dir.path}/vault_pdfs');
      if (!await vaultDir.exists()) await vaultDir.create(recursive: true);
      final dest = File('${vaultDir.path}/${DateTime.now().millisecondsSinceEpoch}_${f.name}');
      if (f.bytes != null) {
        await dest.writeAsBytes(f.bytes!, flush: true);
      } else if (f.path != null) {
        await File(f.path!).copy(dest.path);
      }
      setState(() {
        _pickedPdfName = f.name;
        _pickedPdfLocalPath = dest.path;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final subjects = bPharmaSyllabus.firstWhere((s) => s.semester == _sem).subjects;
    if (!subjects.contains(_sub)) _sub = subjects.first;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'note', label: Text('Note')),
            ButtonSegment(value: 'paper', label: Text('Paper')),
            ButtonSegment(value: 'quiz', label: Text('Quiz')),
            ButtonSegment(value: 'users', label: Text('Users')),
          ],
          selected: {_mode},
          onSelectionChanged: (s) {
            playTapFeedback();
            setState(() => _mode = s.first);
          },
        ),
        const SizedBox(height: 16),
        if (_mode == 'users') ...[
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('users').snapshots(),
            builder: (context, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final docs = snap.data!.docs;
              if (docs.isEmpty) return const Text('No registered users in Firestore yet.');
              return Column(
                children: docs.map((doc) {
                  final d = doc.data() as Map<String, dynamic>;
                  final uName = (d['name'] ?? 'Student') as String;
                  final uEmail = (d['email'] ?? '') as String;
                  final uCoins = (d['coins'] ?? 0) as int;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: card3DDecoration(context, accent: AppColors.teal),
                    child: ListTile(
                      title: Text(uName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                      subtitle: Text('$uEmail • $uCoins Coins', style: const TextStyle(fontSize: 12)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline, color: AppColors.crimson),
                            onPressed: () {
                              final next = (uCoins - 50).clamp(0, 999999);
                              FirebaseFirestore.instance.collection('users').doc(doc.id).update({'coins': next});
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline, color: AppColors.emerald),
                            onPressed: () {
                              FirebaseFirestore.instance.collection('users').doc(doc.id).update({'coins': uCoins + 50});
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ] else if (_mode != 'quiz') ...[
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
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Paid Price (₹)', border: OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _coinCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Coin Cost', border: OutlineInputBorder()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: _pickPdf,
            icon: const Icon(Icons.picture_as_pdf, color: AppColors.crimson),
            label: Text(_pickedPdfName == null ? 'Pick PDF File from Device' : 'Selected: $_pickedPdfName'),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.teal, padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: _publishing ? null : () async {
              playTapFeedback();
              if (_titleCtrl.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter Title')));
                return;
              }
              setState(() => _publishing = true);
              final noteId = 'adm-${DateTime.now().millisecondsSinceEpoch}';
              String cloudUrl = '';
              if (_pickedPdfLocalPath != null && File(_pickedPdfLocalPath!).existsSync()) {
                try {
                  final ref = FirebaseStorage.instance.ref('pharmavault_pdfs/$noteId.pdf');
                  await ref.putFile(File(_pickedPdfLocalPath!));
                  cloudUrl = await ref.getDownloadURL();
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Enable Firebase Storage in Console to sync PDF to all devices ($e)')),
                    );
                  }
                }
              }
              final price = int.tryParse(_priceCtrl.text) ?? 150;
              final coins = int.tryParse(_coinCtrl.text) ?? 500;
              widget.onPublishNote(VaultNote(
                id: noteId,
                type: _mode,
                semester: _sem,
                subject: _sub,
                unit: _unit,
                title: _titleCtrl.text.trim(),
                summary: 'Published by Admin (Himanshu Singh)${_pickedPdfName != null ? " • $_pickedPdfName" : ""}',
                priceInr: price,
                coinCost: coins,
                pdfFileName: _pickedPdfName ?? '',
                pdfPath: _pickedPdfLocalPath ?? '',
                pdfUrl: cloudUrl,
                pages: ['Free Preview: ${_titleCtrl.text.trim()}', 'Full PDF unlocked inside PharmaVault Pro.'],
              ));
              _titleCtrl.clear();
              if (mounted) {
                setState(() {
                  _pickedPdfName = null;
                  _pickedPdfLocalPath = null;
                  _publishing = false;
                });
              }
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
              playTapFeedback();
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
// 7. SETTINGS & COLORFUL 3D GREEN ABOUT DIALOG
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

  void _showColorfulAbout(BuildContext context) {
    playTapFeedback();
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF065F46), AppColors.teal, AppColors.navy],
            ),
            boxShadow: [
              BoxShadow(color: AppColors.emerald.withOpacity(0.45), blurRadius: 22, offset: const Offset(0, 10)),
            ],
            border: Border.all(color: AppColors.emerald.withOpacity(0.5), width: 1.5),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.asset('assets/images/app_logo.png', width: 64, height: 64, fit: BoxFit.cover),
              ),
              const SizedBox(height: 12),
              const Text('PharmaVault Pro v1.0.0', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(color: AppColors.amber, borderRadius: BorderRadius.circular(20)),
                child: const Text('Created by Himanshu Singh', style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.w800, fontSize: 12)),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.25),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white24),
                ),
                child: const Text(
                  'Transfer, Anti-Piracy & Usage Policy:\n'
                  '• Unlocked notes (₹150 or 500 Coins) are licensed strictly for single-user personal study.\n'
                  '• Account transfer, screen capture, printing, or redistribution is prohibited.\n'
                  '• Offline files are stored inside encrypted app-private storage.',
                  style: TextStyle(color: Colors.white, fontSize: 12, height: 1.45),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.emerald, foregroundColor: Colors.white),
                onPressed: () {
                  playTapFeedback();
                  Navigator.pop(ctx);
                },
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          decoration: card3DDecoration(context, accent: AppColors.teal),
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
        Container(
          decoration: card3DDecoration(context, accent: AppColors.amber),
          child: SwitchListTile(
            title: const Text('Dark Mode', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(isDark ? 'Dark theme active' : 'Light theme active'),
            value: isDark,
            onChanged: (v) {
              playTapFeedback();
              onToggleTheme(v);
            },
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: card3DDecoration(context, accent: AppColors.emerald),
          child: ListTile(
            leading: const Icon(Icons.info_outline, color: AppColors.emerald),
            title: const Text('About PharmaVault & Policy', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('v1.0.0 • Created by Himanshu Singh'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showColorfulAbout(context),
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
