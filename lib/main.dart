import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String supabaseUrl = 'SIZNING_SUPABASE_URL_MANZILINGIZ';
const String supabaseAnonKey = 'SIZNING_SUPABASE_ANON_KEY_KALITINGIZ';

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
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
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
  String _status = 'Tayyor. Supabase ulanishini tekshiring.';
  bool _loading = false;

  Future<void> _testConnection() async {
    setState(() {
      _loading = true;
      _status = 'Supabase bilan bog‘lanmoqda...';
    });

    try {
      final client = Supabase.instance.client;
      final data = await client.from('students').select().limit(1);
      setState(() {
        _status = 'Ulandi! Bazadan ${data.length} ta yozuv o‘qildi.';
      });
    } catch (e) {
      setState(() {
        _status = 'Xato: $e';
      });
    } finally {
      setState(() {
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('4-son Texnikum — Face Kiosk'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.face_retouching_natural, size: 72, color: Colors.blue),
            const SizedBox(height: 16),
            Text(
              _status,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _loading ? null : _testConnection,
              child: Text(_loading ? 'Tekshirilmoqda...' : 'Supabase ulanishini tekshirish'),
            ),
          ],
        ),
      ),
    );
  }
}
