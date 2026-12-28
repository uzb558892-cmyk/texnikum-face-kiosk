import 'dart:math';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String kSupabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://ipbgprkamlbgwjneools.supabase.co',
);

const String kSupabaseAnonKey = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  defaultValue: 'Sb_publishable_yVAWNUlazBZIkBD_QJ6JtA_CzmTvej-',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: kSupabaseUrl,
    anonKey: kSupabaseAnonKey,
  );
  runApp(const TexnikumKioskApp());
}

class TexnikumKioskApp extends StatelessWidget {
  const TexnikumKioskApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '4-SON TEXNIKUM Kiosk',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
      ),
      home: const KioskHomePage(),
    );
  }
}

class KioskHomePage extends StatefulWidget {
  const KioskHomePage({super.key});

  @override
  State<KioskHomePage> createState() => _KioskHomePageState();
}

class _KioskHomePageState extends State<KioskHomePage> {
  final SupabaseClient _supabase = Supabase.instance.client;

  bool _loading = false;
  String _statusText = 'Tayyor';
  int _selectedPara = 1;

  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _validDescriptors = [];
  Map<String, dynamic>? _lastMatchedStudent;
  double? _lastEuclidean;
  double? _lastCosine;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  List<double>? _parseDescriptor(dynamic raw) {
    if (raw is! List) return null;
    final List<double> result = [];
    for (final item in raw) {
      if (item is num) {
        result.add(item.toDouble());
      } else if (item is String) {
        final parsed = double.tryParse(item);
        if (parsed == null) return null;
        result.add(parsed);
      } else {
        return null;
      }
    }
    if (result.length != 128) return null;
    return result;
  }

  double _euclideanDistance(List<double> a, List<double> b) {
    double sum = 0.0;
    for (int i = 0; i < a.length; i++) {
      final diff = a[i] - b[i];
      sum += diff * diff;
    }
    return sqrt(sum);
  }

  double _cosineSimilarity(List<double> a, List<double> b) {
    double dot = 0.0;
    double normA = 0.0;
    double normB = 0.0;
    for (int i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];
    }
    if (normA == 0.0 || normB == 0.0) return 0.0;
    return dot / (sqrt(normA) * sqrt(normB));
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _statusText = "Baza ma'lumotlari yuklanmoqda...";
    });

    try {
      final studentsRes = await _supabase
          .from('students')
          .select('id, full_name, group_name');

      final descriptorsRes = await _supabase
          .from('student_face_descriptors')
          .select('student_id, descriptor');

      final List<Map<String, dynamic>> studentsList = [];
      for (final item in (studentsRes as List)) {
        if (item is Map) {
          studentsList.add(Map<String, dynamic>.from(item));
        }
      }

      final Map<String, Map<String, dynamic>> studentById = {
        for (final s in studentsList) '${s['id']}': s,
      };

      final List<Map<String, dynamic>> parsedDescriptors = [];
      for (final row in (descriptorsRes as List)) {
        if (row is Map) {
          final vec = _parseDescriptor(row['descriptor']);
          if (vec != null) {
            final studentId = '${row['student_id']}';
            parsedDescriptors.add({
              'student_id': studentId,
              'student': studentById[studentId],
              'vector': vec,
            });
          }
        }
      }

      setState(() {
        _students = studentsList;
        _validDescriptors = parsedDescriptors;
        _statusText =
            "Yuklandi: ${_students.length} o'quvchi, ${_validDescriptors.length} ta 128-d deskriptor";
      });
    } catch (e) {
      setState(() {
        _statusText = 'Yuklashda xato: $e';
      });
    } finally {
      setState(() {
        _loading = false;
      });
    }
  }

  void _matchProbeDescriptor(List<double> probe) {
    if (_validDescriptors.isEmpty) {
      setState(() {
        _statusText = 'Bazadan yaroqli 128-d deskriptor topilmadi';
      });
      return;
    }

    Map<String, dynamic>? bestEntry;
    double bestDistance = double.infinity;
    double bestCosine = -1.0;

    for (final entry in _validDescriptors) {
      final List<double> vec = entry['vector'] as List<double>;
      final dist = _euclideanDistance(probe, vec);
      final cosSim = _cosineSimilarity(probe, vec);

      if (dist < bestDistance) {
        bestDistance = dist;
        bestCosine = cosSim;
        bestEntry = entry;
      }
    }

    setState(() {
      _lastMatchedStudent = bestEntry?['student'] as Map<String, dynamic>?;
      _lastEuclidean = bestDistance;
      _lastCosine = bestCosine;
      final name = _lastMatchedStudent?['full_name'] ?? "Noma'lum";
      _statusText =
          'Eng yaqin: $name | Dist: ${bestDistance.toStringAsFixed(4)} | Cos: ${bestCosine.toStringAsFixed(4)}';
    });
  }

  Future<void> _markAttendance(String studentId) async {
    setState(() {
      _loading = true;
      _statusText = 'Davomat yozilmoqda...';
    });

    try {
      final today = DateTime.now().toIso8601String().split('T').first;
      await _supabase.rpc(
        'mark_attendance',
        params: {
          'p_student_id': studentId,
          'p_lesson_date': today,
          'p_para': _selectedPara,
          'p_status': 'present',
        },
      );

      setState(() {
        _statusText = 'Davomat yozildi (sana: $today, para: $_selectedPara)';
      });
    } catch (e) {
      setState(() {
        _statusText = 'RPC xatosi: $e';
      });
    } finally {
      setState(() {
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final matchedId = _lastMatchedStudent?['id']?.toString();

    return Scaffold(
      appBar: AppBar(
        title: const Text('4-SON TEXNIKUM — Face Kiosk'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _loadData,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _statusText,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Para: '),
                const SizedBox(width: 8),
                DropdownButton<int>(
                  value: _selectedPara,
                  items: List.generate(
                    6,
                    (i) => DropdownMenuItem(
                      value: i + 1,
                      child: Text('${i + 1}-para'),
                    ),
                  ),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedPara = val);
                    }
                  },
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: _loading || _validDescriptors.isEmpty
                      ? null
                      : () {
                          final List<double> sampleProbe = List<double>.from(
                            _validDescriptors.first['vector'] as List<double>,
                          );
                          _matchProbeDescriptor(sampleProbe);
                        },
                  icon: const Icon(Icons.face_retouching_natural),
                  label: const Text('Test Matching'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_lastMatchedStudent != null)
              Card(
                color: Colors.green.shade50,
                child: ListTile(
                  title: Text(
                    "${_lastMatchedStudent!['full_name'] ?? "O'quvchi"}",
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    "Guruh: ${_lastMatchedStudent!['group_name'] ?? '-'} • "
                    'Euclidean: ${_lastEuclidean?.toStringAsFixed(4) ?? '-'} • '
                    'Cosine: ${_lastCosine?.toStringAsFixed(4) ?? '-'}',
                  ),
                  trailing: ElevatedButton(
                    onPressed: _loading || matchedId == null
                        ? null
                        : () => _markAttendance(matchedId),
                    child: const Text('Davomat'),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            const Text(
              "O'quvchilar ro'yxati:",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView.builder(
                itemCount: _students.length,
                itemBuilder: (context, index) {
                  final s = _students[index];
                  final sid = '${s['id']}';
                  return ListTile(
                    dense: true,
                    leading: const Icon(Icons.person),
                    title: Text("${s['full_name'] ?? "Noma'lum"}"),
                    subtitle: Text("Guruh: ${s['group_name'] ?? '-'}"),
                    trailing: TextButton(
                      onPressed: _loading ? null : () => _markAttendance(sid),
                      child: const Text('Belgilash'),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
