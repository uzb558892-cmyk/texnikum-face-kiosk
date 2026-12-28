import 'dart:math';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String supabaseUrl = 'https://ipbgprkamlbgwjneools.supabase.co';
const String supabaseAnonKey =
    'sb_publishable_yVAWNUlazBZIkBD_QJ6JtA_CzmTvej-';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: supabaseUrl,
    anonKey: supabaseAnonKey,
  );

  runApp(const TexnikumKioskApp());
}

class FaceMatchResult {
  final String studentId;
  final double distance;
  final double similarityPct;

  FaceMatchResult({
    required this.studentId,
    required this.distance,
    required this.similarityPct,
  });
}

double euclideanDistance(List<double> a, List<double> b) {
  final len = min(a.length, b.length);
  double sum = 0;
  for (int i = 0; i < len; i++) {
    final diff = a[i] - b[i];
    sum += diff * diff;
  }
  return sqrt(sum);
}

double cosineSimilarityPct(List<double> a, List<double> b) {
  final len = min(a.length, b.length);
  double dot = 0, normA = 0, normB = 0;
  for (int i = 0; i < len; i++) {
    dot += a[i] * b[i];
    normA += a[i] * a[i];
    normB += b[i] * b[i];
  }
  if (normA == 0 || normB == 0) return 0;
  final cosSim = dot / (sqrt(normA) * sqrt(normB));
  return ((cosSim + 1) / 2) * 100;
}

class TexnikumKioskApp extends StatelessWidget {
  const TexnikumKioskApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '4-son Texnikum Kiosk',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const KioskDashboardPage(),
    );
  }
}

class KioskDashboardPage extends StatefulWidget {
  const KioskDashboardPage({super.key});

  @override
  State<KioskDashboardPage> createState() => _KioskDashboardPageState();
}

class _KioskDashboardPageState extends State<KioskDashboardPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _paraController = TextEditingController(text: '1');

  String _status = 'Tayyor. Bazadagi o‘quvchilar va 128-d face deskriptorlarni yuklang.';
  bool _loading = false;
  List> _students = [];
  List> _validDescriptors = [];
  String? _selectedStudentId;
  FaceMatchResult? _bestMatch;

  SupabaseClient get _db => Supabase.instance.client;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _paraController.dispose();
    super.dispose();
  }

  List<double>? _parseDescriptor(dynamic raw) {
    if (raw is! List) return null;
    final vec = <double>[];
    for (final item in raw) {
      if (item is num) {
        vec.add(item.toDouble());
      } else {
        return null;
      }
    }
    return vec.length == 128 ? vec : null;
  }

  Future<void> _signInOperator() async {
    setState(() {
      _loading = true;
      _status = 'Akkauntga kirilmoqda...';
    });
    try {
      await _db.auth.signInWithPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      await _loadFaceData();
    } catch (e) {
      setState(() => _status = 'Kirish xatosi: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _loadFaceData() async {
    setState(() {
      _loading = true;
      _status = 'O‘quvchilar va face deskriptorlar yuklanmoqda...';
    });
    try {
      final studentsRes = await _db
          .from('students')
          .select('id, full_name, group_id, is_active')
          .eq('is_active', true)
          .order('full_name');

      final descriptorsRes = await _db
          .from('student_face_descriptors')
          .select('id, student_id, sample_index, descriptor');

      final parsed = >[];
      for (final row in descriptorsRes) {
        final vec = _parseDescriptor(row['descriptor']);
        if (vec != null) {
          parsed.add({
            'student_id': row['student_id'].toString(),
            'vector': vec,
          });
        }
      }

      final studentsList = List>.from(studentsRes);
      setState(() {
        _students = studentsList;
        _validDescriptors = parsed;
        if (studentsList.isNotEmpty && _selectedStudentId == null) {
          _selectedStudentId = studentsList.first['id'].toString();
        }
        _status =
            'Yuklandi: ${studentsList.length} ta o‘quvchi, ${parsed.length} ta yaroqli (128-d) namuna.';
      });
    } catch (e) {
      setState(() => _status = 'Baza o‘qish xatosi: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  void _matchProbeDescriptor(List<double> probe) {
    if (_validDescriptors.isEmpty) {
      setState(() => _status = 'Solishtirish uchun yaroqli deskriptorlar yo‘q.');
      return;
    }

    FaceMatchResult? best;
    for (final item in _validDescriptors) {
      final vec = item['vector'] as List<double>;
      final dist = euclideanDistance(probe, vec);
      final sim = cosineSimilarityPct(probe, vec);
      if (best == null || dist < best.distance) {
        best = FaceMatchResult(
          studentId: item['student_id'] as String,
          distance: dist,
          similarityPct: sim,
        );
      }
    }

    setState(() {
      _bestMatch = best;
      if (best != null) {
        _selectedStudentId = best.studentId;
        _status =
            'Eng yaqin moslik: student_id=${best.studentId} | dist=${best.distance.toStringAsFixed(3)} | sim=${best.similarityPct.toStringAsFixed(1)}%';
      }
    });
  }

  Future<void> _markAttendance(String studentId, {String note = 'Android Face Kiosk'}) async {
    final para = int.tryParse(_paraController.text.trim()) ?? 1;
    final today = DateTime.now().toIso8601String().split('T').first;

    setState(() {
      _loading = true;
      _status = 'Davomat yozilmoqda ($today, $para-para)...';
    });
    try {
      await _db.rpc(
        'mark_attendance',
        params: {
          'p_student_id': studentId,
          'p_lesson_date': today,
          'p_para': para,
          'p_status': 'present',
          'p_note': note,
        },
      );
      setState(() {
        _status = 'Davomat yozildi: student_id=$studentId, sana=$today, para=$para.';
      });
    } catch (e) {
      setState(() => _status = 'RPC xatosi: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userEmail = _db.auth.currentUser?.email;

    return Scaffold(
      appBar: AppBar(
        title: const Text('4-son Texnikum — Face Kiosk'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_status, style: const TextStyle(fontSize: 15)),
              ),
            ),
            const SizedBox(height: 12),
            if (userEmail == null) ...[
              TextField(
                controller: _emailController,
                decoration: const InputDecoration(
                  labelText: 'Operator email (RLS uchun)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Parol',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: _loading ? null : _signInOperator,
                child: const Text('Supabase akkauntga kirish'),
              ),
              const Divider(height: 24),
            ] else
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('Kirilgan: $userEmail'),
              ),
            ElevatedButton(
              onPressed: _loading ? null : _loadFaceData,
              child: const Text('Students va 128-d Descriptors yuklash'),
            ),
            const SizedBox(height: 12),
            if (_students.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                value: _selectedStudentId,
                decoration: const InputDecoration(
                  labelText: 'O‘quvchini tanlash',
                  border: OutlineInputBorder(),
                ),
                items: _students
                    .map(
                      (s) => DropdownMenuItem<String>(
                        value: s['id'].toString(),
                        child: Text(s['full_name']?.toString() ?? 'Nomsiz'),
                      ),
                    )
                    .toList(),
                onChanged: (val) => setState(() => _selectedStudentId = val),
              ),
              const SizedBox(height: 8),
              if (_validDescriptors.isNotEmpty)
                OutlinedButton(
                  onPressed: _loading
                      ? null
                      : () {
                          final sampleVec =
                              _validDescriptors.first['vector'] as List<double>;
                          _matchProbeDescriptor(sampleVec);
                        },
                  child: const Text('1-namuna vektori bilan matching test'),
                ),
              const SizedBox(height: 8),
              TextField(
                controller: _paraController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Para raqami (1, 2, 3...)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _loading || _selectedStudentId == null
                    ? null
                    : () => _markAttendance(_selectedStudentId!),
                child: const Text('mark_attendance yuborish'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
