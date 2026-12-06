import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const WiFiShadowApp());

class WiFiShadowApp extends StatelessWidget {
  const WiFiShadowApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'WiFi Shadow',
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF090D16),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF46D7E8),
        brightness: Brightness.dark,
      ),
      useMaterial3: true,
      cardTheme: CardThemeData(
        color: const Color(0xFF131D2B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    home: const AnalyzerPage(),
  );
}

class WifiNetwork {
  final String ssid, bssid, security;
  final int rssi, frequency;
  WifiNetwork.fromMap(Map<dynamic, dynamic> m)
      : ssid = (m['ssid'] ?? '').toString(),
        bssid = (m['bssid'] ?? '').toString(),
        security = (m['security'] ?? 'غير معروف').toString(),
        rssi = (m['rssi'] as num?)?.toInt() ?? 0,
        frequency = (m['frequency'] as num?)?.toInt() ?? 0;
  String get signal => rssi >= -55 ? 'قوية' : rssi >= -70 ? 'متوسطة' : 'ضعيفة';
}

class AnalyzerPage extends StatefulWidget {
  const AnalyzerPage({super.key});
  @override
  State<AnalyzerPage> createState() => _AnalyzerPageState();
}

class _AnalyzerPageState extends State<AnalyzerPage> {
  static const platform = MethodChannel('wifi_shadow/native');
  bool loading = false;
  String status = 'امنح الأذونات اللازمة لبدء فحص الشبكات القريبة.';
  List<WifiNetwork> networks = [];
  Map<String, dynamic> connection = {};
  final password = TextEditingController();
  String passwordGrade = 'لم يتم الفحص';

  Future<void> scan() async {
    setState(() { loading = true; status = 'جارٍ طلب فحص Wi-Fi من نظام Android…'; });
    try {
      final granted = await platform.invokeMethod<bool>('requestWifiPermissions') ?? false;
      if (!granted) {
        setState(() => status = 'لم تُمنح أذونات الموقع والأجهزة القريبة. فعّلها من إعدادات التطبيق ثم أعد المحاولة.');
        return;
      }
      final raw = await platform.invokeMethod<List<dynamic>>('scanWifi');
      final data = raw ?? [];
      final parsed = data.map((e) => WifiNetwork.fromMap(Map<dynamic, dynamic>.from(e as Map))).toList();
      final conn = await platform.invokeMethod<Map<dynamic, dynamic>>('getConnection');
      setState(() {
        networks = parsed;
        connection = Map<String, dynamic>.from(conn ?? {});
        status = parsed.isEmpty
          ? 'لم تصل نتائج مسح. تأكد من تشغيل Wi-Fi وخدمات الموقع، ثم أعد المحاولة بعد قليل.'
          : 'اكتمل الفحص. النتائج المعروضة هي ما أتاحه نظام Android.';
      });
    } on PlatformException catch (e) {
      setState(() => status = 'تعذر إكمال الفحص: ${e.message ?? e.code}');
    } catch (e) {
      setState(() => status = 'حدث خطأ غير متوقع: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  int passwordScore(String p) {
    if (p.isEmpty) return 0;
    int s = 0;
    if (p.length >= 16) s += 2; else if (p.length >= 12) s++;
    if (RegExp(r'[a-z]').hasMatch(p)) s++;
    if (RegExp(r'[A-Z]').hasMatch(p)) s++;
    if (RegExp(r'\d').hasMatch(p)) s++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) s++;
    if (RegExp(r'(.)\1{3,}').hasMatch(p)) s--;
    if (RegExp(r'password|123456|qwerty|admin', caseSensitive: false).hasMatch(p)) s = 0;
    return s.clamp(0, 6).toInt();
  }

  Color gradeColor(int s) => s >= 5 ? const Color(0xFF35D39A) : s >= 3 ? const Color(0xFFFFBD59) : const Color(0xFFFF647C);

  @override
  void dispose() { password.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final score = passwordScore(password.text);
    final connected = connection['ssid']?.toString();
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.wifi_tethering, color: Color(0xFF46D7E8)),
          SizedBox(width: 10),
          Text('WiFi Shadow', style: TextStyle(fontWeight: FontWeight.bold)),
        ]),
        actions: [Padding(
          padding: const EdgeInsetsDirectional.only(end: 14),
          child: Center(child: Text('ANDROID', style: TextStyle(color: Colors.cyan.shade200, fontSize: 11, letterSpacing: 1.5))),
        )],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(colors: [Color(0xFF17334A), Color(0xFF121A2B)]),
              border: Border.all(color: const Color(0xFF29445C)),
            ),
            child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('تحليل أمان الشبكات اللاسلكية', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              Text('اكتشف الشبكات القريبة، راجع قوة الإشارة ومؤشرات التشفير، وحسّن حماية شبكتك.', style: TextStyle(color: Color(0xFFACBBD0), height: 1.7)),
            ]),
          ),
          const SizedBox(height: 14),
          _section('الشبكة المتصل بها', Icons.router, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _info('اسم الشبكة', connected?.isNotEmpty == true ? connected! : 'غير متاح'),
            _info('عنوان BSSID', connection['bssid']?.toString() ?? 'غير متاح'),
            _info('قوة الإشارة', connection['rssi']?.toString() ?? 'غير متاح'),
            _info('التردد', connection['frequency']?.toString() ?? 'غير متاح'),
          ])),
          const SizedBox(height: 14),
          _section('فحص الشبكات القريبة', Icons.radar, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FilledButton.icon(
              onPressed: loading ? null : scan,
              icon: loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.search),
              label: Text(loading ? 'جارٍ الفحص…' : 'بدء فحص Wi-Fi'),
            ),
            const SizedBox(height: 10),
            Text(status, style: const TextStyle(color: Color(0xFFACBBD0), height: 1.6)),
            const SizedBox(height: 8),
            if (networks.isEmpty) const Text('لا توجد نتائج بعد.', style: TextStyle(color: Colors.white54))
            else ...networks.map((n) => Container(
              margin: const EdgeInsets.only(top: 9),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(color: const Color(0xFF0B1421), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF26364C))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n.ssid.isEmpty ? '(شبكة مخفية)' : n.ssid, style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 7),
                Wrap(spacing: 12, runSpacing: 5, children: [
                  _tag('الحماية: ${n.security}'),
                  _tag('الإشارة: ${n.rssi} dBm (${n.signal})'),
                  _tag('${n.frequency} MHz'),
                ]),
                Text('BSSID: ${n.bssid}', style: const TextStyle(fontSize: 10, color: Colors.white54)),
              ]),
            )),
          ])),
          const SizedBox(height: 14),
          _section('اختبار قوة كلمة المرور', Icons.password, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('أدخل كلمة مرور شبكتك اختيارياً. تتم المعالجة على الجهاز ولا تُرسل إلى الإنترنت.', style: TextStyle(color: Color(0xFFACBBD0), height: 1.6)),
            const SizedBox(height: 12),
            TextField(
              controller: password,
              obscureText: true,
              onChanged: (_) => setState(() => passwordGrade = passwordScore(password.text) >= 5 ? 'قوية' : passwordScore(password.text) >= 3 ? 'متوسطة' : 'ضعيفة'),
              decoration: const InputDecoration(labelText: 'كلمة مرور الشبكة', border: OutlineInputBorder(), prefixIcon: Icon(Icons.lock_outline)),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: LinearProgressIndicator(value: score / 6, minHeight: 8, color: gradeColor(score), backgroundColor: const Color(0xFF2A3547))),
              const SizedBox(width: 12),
              Text(password.text.isEmpty ? '—' : '$score/6', style: TextStyle(color: gradeColor(score), fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 6),
            Text(password.text.isEmpty ? 'لم يتم إدخال كلمة مرور' : 'التقييم: ${score >= 5 ? 'قوية' : score >= 3 ? 'متوسطة' : 'ضعيفة'}', style: TextStyle(color: gradeColor(score))),
          ])),
          const SizedBox(height: 14),
          _section('توصيات الحماية', Icons.shield_outlined, const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _bullet('استخدم WPA3 أو WPA2-AES، وتجنب WEP وWPA القديم.'),
            _bullet('عطّل WPS إن لم تكن بحاجة إليه.'),
            _bullet('حدّث البرنامج الثابت للموجّه من المصدر الرسمي.'),
            _bullet('غيّر كلمة مرور إدارة الموجّه الافتراضية.'),
            _bullet('استخدم كلمة مرور طويلة وفريدة وأنشئ شبكة ضيوف.'),
          ])),
          const SizedBox(height: 16),
          const Text('تنبيه: نتائج المسح تعتمد على قيود Android ومعدلات تحديث Wi-Fi. هذا التطبيق لا يكسر كلمات المرور ولا يحاول الدخول إلى الشبكات.', style: TextStyle(color: Color(0xFFFFD18A), fontSize: 12, height: 1.7)),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _section(String title, IconData icon, Widget child) => Card(
    child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Icon(icon, color: const Color(0xFF46D7E8)), const SizedBox(width: 9), Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))]),
      const SizedBox(height: 15), child,
    ])),
  );
  Widget _info(String k, String v) => Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [
    Expanded(child: Text(k, style: const TextStyle(color: Colors.white60))),
    Flexible(child: Text(v, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600))),
  ]));
  Widget _tag(String s) => Text(s, style: const TextStyle(fontSize: 11, color: Color(0xFF9DC9D7)));
}

class _bullet extends StatelessWidget {
  final String text;
  const _bullet(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('•  ', style: TextStyle(color: Color(0xFF46D7E8), fontSize: 17)),
      Expanded(child: Text(text, style: const TextStyle(color: Color(0xFFACBBD0), height: 1.5))),
    ]),
  );
}