import '../services/lan_sync.dart';

import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_manager.dart';

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

class BirdGameScreen extends StatefulWidget {
  const BirdGameScreen({super.key});
  @override
  State<BirdGameScreen> createState() => _BirdGameScreenState();
}

class _BirdGameScreenState extends State<BirdGameScreen>
    with SingleTickerProviderStateMixin {
  final random = Random();
  late final Ticker ticker = createTicker(step);
  Duration last = Duration.zero;
  double y = .5, speed = 0, gate = 1, gap = .5;
  int score = 0;
  int? balance;
  String? walletKey;
  String? lanToken;
  var runId = 0;
  Future<void> rewards = Future.value();

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthManager?>()?.user;
    if (user == null) return;
    walletKey = 'bonus_dollars:${user.id}:${user.username.toLowerCase()}';
    if (lanSyncEnabled) {
      lanToken = context.read<AuthManager>().accessToken;
      rewards = lanRequest('wallet', token: lanToken)
          .then<void>((data) {
            if (mounted) {
              setState(() => balance = (data['bonus'] as int) ~/ 100);
            }
          })
          .catchError((Object _) {});
      return;
    }
    rewards = SharedPreferences.getInstance().then((prefs) {
      final spent = int.parse(
        prefs
                .getStringList(
                  'wallet_cents:${walletKey!.substring('bonus_dollars:'.length)}',
                )
                ?.last ??
            '0',
      );
      if (mounted) {
        setState(
          () =>
              balance = ((prefs.getInt(walletKey!) ?? 0) * 100 - spent) ~/ 100,
        );
      }
    });
  }

  void reward() {
    final key = walletKey;
    if (key == null) return;
    final rewardId = '$runId:$score';
    rewards = rewards
        .then((_) async {
          if (lanSyncEnabled) {
            final data = await lanRequest(
              'bonus',
              token: lanToken,
              data: {'reward': rewardId},
            );
            if (mounted) {
              setState(() => balance = (data['bonus'] as int) ~/ 100);
            }
            return;
          }
          final prefs = await SharedPreferences.getInstance();
          await prefs.reload();
          final updated = (prefs.getInt(key) ?? 0) + 10;
          if (!await prefs.setInt(key, updated)) {
            throw StateError('Bonus save failed');
          }
          if (mounted) setState(() => balance = (balance ?? 0) + 10);
        })
        .catchError((Object error) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Не удалось сохранить бонусы')),
            );
          }
        });
  }

  bool lost = false;

  void flap() {
    if (!ticker.isActive) {
      y = .5;
      gate = 1;
      gap = .5;
      score = 0;
      runId = DateTime.now().microsecondsSinceEpoch;
      lost = false;
      last = Duration.zero;
      ticker.start();
    }
    speed = -.48;
    setState(() {});
  }

  void step(Duration elapsed) {
    final dt = min(.04, (elapsed - last).inMicroseconds / 1e6);
    last = elapsed;
    setState(() {
      speed += 1.45 * dt;
      y += speed * dt;
      gate -= (.33 + .055 * (score ~/ 5)) * dt;
      if (y < .035 ||
          y > .965 ||
          (gate < .28 && gate + .13 > .22 && (y - gap).abs() > .15)) {
        lost = true;
        ticker.stop();
      } else if (gate < -.13) {
        score++;
        if (score % 10 == 0) reward();
        gate = 1;
        gap = .27 + random.nextDouble() * .46;
      }
    });
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('Птица · $score'),
      actions: [
        if (balance != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Center(child: Text('Бонусы: \$$balance')),
          ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: LayoutBuilder(
            builder: (context, box) {
              final w = min(box.maxWidth, 520.0), h = box.maxHeight;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: flap,
                child: SizedBox(
                  width: w,
                  height: h,
                  child: ClipRect(
                    child: Stack(
                      children: [
                        const Positioned.fill(
                          child: ColoredBox(color: Color(0xffe2f6ff)),
                        ),
                        Positioned(
                          left: gate * w,
                          top: 0,
                          width: .13 * w,
                          height: (gap - .185) * h,
                          child: const ColoredBox(color: Color(0xff308779)),
                        ),
                        Positioned(
                          left: gate * w,
                          bottom: 0,
                          width: .13 * w,
                          height: (1 - gap - .185) * h,
                          child: const ColoredBox(color: Color(0xff308779)),
                        ),
                        Positioned(
                          left: .25 * w - 16,
                          top: y * h - 16,
                          child: const Icon(
                            Icons.flutter_dash,
                            size: 32,
                            color: Color(0xff8c410d),
                          ),
                        ),
                        if (!ticker.isActive)
                          Center(
                            child: FilledButton(
                              onPressed: flap,
                              child: Text(
                                lost
                                    ? 'Сыграть ещё · $score'
                                    : 'Старт · нажимай, чтобы взлетать',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}
