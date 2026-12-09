import 'dart:async';
import 'package:flutter/material.dart';
import 'package:adhan/adhan.dart';
import 'package:intl/intl.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

void main() {
  runApp(const AdhanApp());
}

class AdhanApp extends StatelessWidget {
  const AdhanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ئەپی بانگ',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const PrayerHomeScreen(),
    );
  }
}

class CityOption {
  final String name;
  final double lat;
  final double lng;

  const CityOption(this.name, this.lat, this.lng);
}

class PrayerHomeScreen extends StatefulWidget {
  const PrayerHomeScreen({super.key});

  @override
  State<PrayerHomeScreen> createState() => _PrayerHomeScreenState();
}

class _PrayerHomeScreenState extends State<PrayerHomeScreen> {
  final List<CityOption> cities = const [
    CityOption('هەولێر', 36.1911, 44.0092),
    CityOption('سلێمانی', 35.5614, 45.4308),
    CityOption('دهۆک', 36.8669, 42.9503),
  ];

  CityOption selectedCity = const CityOption('هەولێر', 36.1911, 44.0092);
  Madhab selectedMadhab = Madhab.shafi;

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  bool _notifReady = false;

  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _initNotificationsAndSchedule();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _now = DateTime.now();
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _initNotificationsAndSchedule() async {
    try {
      tz.initializeTimeZones();

      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _notifications.initialize(initSettings);

      final androidPlugin = _notifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.requestExactAlarmsPermission();

      _notifReady = true;
      await _scheduleTodayPrayers();
    } catch (_) {}
  }

  PrayerTimes _getPrayerTimes() {
    final coordinates = Coordinates(selectedCity.lat, selectedCity.lng);
    final params = CalculationMethod.muslim_world_league.getParameters();
    params.madhab = selectedMadhab;
    final dateComponents = DateComponents.from(_now);
    return PrayerTimes(coordinates, dateComponents, params);
  }

  String _prayerNameKu(Prayer prayer) {
    switch (prayer) {
      case Prayer.fajr:
        return 'بەیانی';
      case Prayer.sunrise:
        return 'خۆرهەڵاتن';
      case Prayer.dhuhr:
        return 'نیوەڕۆ';
      case Prayer.asr:
        return 'عەسر';
      case Prayer.maghrib:
        return 'مەغریب';
      case Prayer.isha:
        return 'عیشا';
      case Prayer.none:
        return 'بەیانی سبەی';
    }
  }

  Future<void> _scheduleTodayPrayers() async {
    if (!_notifReady) return;
    await _notifications.cancelAll();

    final prayers = _getPrayerTimes();
    final scheduledList = [
      {'id': 1, 'name': 'بەیانی', 'time': prayers.fajr},
      {'id': 2, 'name': 'نیوەڕۆ', 'time': prayers.dhuhr},
      {'id': 3, 'name': 'عەسر', 'time': prayers.asr},
      {'id': 4, 'name': 'مەغریب', 'time': prayers.maghrib},
      {'id': 5, 'name': 'عیشا', 'time': prayers.isha},
    ];

    for (final item in scheduledList) {
      final time = item['time'] as DateTime;
      if (time.isAfter(DateTime.now())) {
        final scheduledDate = tz.TZDateTime.from(time, tz.local);

        const androidDetails = AndroidNotificationDetails(
          'adhan_channel_id',
          'کاتەکانی نوێژ',
          channelDescription: 'ئاگادارکەرەوەی کاتی نوێژەکان',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
        );

        const iosDetails = DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        );

        const details = NotificationDetails(
          android: androidDetails,
          iOS: iosDetails,
        );

        await _notifications.zonedSchedule(
          item['id'] as int,
          'کاتی نوێژی ${item['name']} هات',
          'کاتی نوێژ لە ${selectedCity.name} هاتووە',
          scheduledDate,
          details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
    }
  }

  String _formatDuration(Duration d) {
    if (d.isNegative) return '00:00:00';
    final hours = d.inHours.toString().padLeft(2, '0');
    final minutes = (d.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final prayers = _getPrayerTimes();
    final nextPrayer = prayers.nextPrayer();
    DateTime? nextPrayerTime = prayers.timeForPrayer(nextPrayer);

    if (nextPrayer == Prayer.none || nextPrayerTime == null) {
      final tomorrow = _now.add(const Duration(days: 1));
      final tomorrowPrayers = PrayerTimes(
        Coordinates(selectedCity.lat, selectedCity.lng),
        DateComponents.from(tomorrow),
        CalculationMethod.muslim_world_league.getParameters()
          ..madhab = selectedMadhab,
      );
      nextPrayerTime = tomorrowPrayers.fajr;
    }

    final remaining = nextPrayerTime.difference(_now);

    final listItems = [
      {'prayer': Prayer.fajr, 'time': prayers.fajr},
      {'prayer': Prayer.sunrise, 'time': prayers.sunrise},
      {'prayer': Prayer.dhuhr, 'time': prayers.dhuhr},
      {'prayer': Prayer.asr, 'time': prayers.asr},
      {'prayer': Prayer.maghrib, 'time': prayers.maghrib},
      {'prayer': Prayer.isha, 'time': prayers.isha},
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('کاتەکانی نوێژ و بانگ'),
          centerTitle: true,
        ),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<CityOption>(
                      value: selectedCity,
                      decoration: const InputDecoration(
                        labelText: 'شار',
                        border: OutlineInputBorder(),
                      ),
                      items: cities
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c.name),
                              ))
                          .toList(),
                      onChanged: (val) async {
                        if (val != null) {
                          setState(() => selectedCity = val);
                          await _scheduleTodayPrayers();
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<Madhab>(
                      value: selectedMadhab,
                      decoration: const InputDecoration(
                        labelText: 'مەزهەب',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: Madhab.shafi,
                          child: Text('شافیعی'),
                        ),
                        DropdownMenuItem(
                          value: Madhab.hanafi,
                          child: Text('حەنەفی'),
                        ),
                      ],
                      onChanged: (val) async {
                        if (val != null) {
                          setState(() => selectedMadhab = val);
                          await _scheduleTodayPrayers();
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Card(
                color: Colors.teal.shade700,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(
                        'نوێژی داهاتوو: ${_prayerNameKu(nextPrayer)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'کاتی ماوە: ${_formatDuration(remaining)}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 18,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView.builder(
                  itemCount: listItems.length,
                  itemBuilder: (context, index) {
                    final prayer = listItems[index]['prayer'] as Prayer;
                    final time = listItems[index]['time'] as DateTime;
                    final isNext = prayer == nextPrayer;

                    return Card(
                      color: isNext ? Colors.teal.shade50 : null,
                      margin: const EdgeInsets.only(bottom: 10
