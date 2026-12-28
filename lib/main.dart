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

  String _status = 'Tayyor. Bazadagi o‘quvchilar va face deskriptorlarni yuklang.';
  bool _loading = false;
  List> _students = [];
  int _descriptorsCount = 0;
  String? _selectedStudentId;

  SupabaseClient get _db => Supabase.instance.client;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _paraController.dispose();
    super.dispose();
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
          .select('id, student_id, sample_index');

      final studentsList = List>.from(studentsRes);
      setState(() {
        _students = studentsList;
        _descriptorsCount = descriptorsRes.length;
        if (studentsList.isNotEmpty && _selectedStudentId == null) {
          _selectedStudentId = studentsList.first['id'].toString();
        }
        _status =
            'Yuklandi: ${studentsList.length} ta faol o‘quvchi, ${_descriptorsCount} ta face namuna.';
      });
    } catch (e) {
      setState(() => _status = 'Baza o‘qish xatosi: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _markAttendanceTest() async {
    if (_selectedStudentId == null) return;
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
          'p_student_id': _selectedStudentId,
          'p_lesson_date': today,
          'p_para': para,
          'p_status': 'present',
          'p_note': 'Android Face Kiosk',
        },
      );
      setState(() {
        _status = 'Davomat yozildi: sana=$today, para=$para, holat=present.';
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
              child: const Text('Students va Face Descriptors yuklash'),
            ),
            const SizedBox(height: 12),
            if (_students.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                value: _selectedStudentId,
                decoration: const InputDecoration(
                  labelText: 'O‘quvchini tanlash (test uchun)',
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
                onPressed: _loading ? null : _markAttendanceTest,
                child: const Text('mark_attendance test yuborish'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
