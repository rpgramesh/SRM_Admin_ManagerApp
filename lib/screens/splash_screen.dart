import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'admin_auth_gate.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  late final VideoPlayerController _controller;
  bool _navigated = false;
  bool _videoFailed = false;
  Timer? _fallbackTimer;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.asset(
      'assets/videos/dn_splash_green.mp4',
    )
      ..setLooping(false)
      ..setVolume(0);
    _controller.addListener(_onVideoChanged);
    _controller.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      _controller.play();
    }).catchError((_) {
      if (!mounted) return;
      setState(() => _videoFailed = true);
      _fallbackTimer?.cancel();
      _fallbackTimer = Timer(const Duration(seconds: 3), _goNext);
    });
    _fallbackTimer = Timer(const Duration(seconds: 8), _goNext);
  }

  void _onVideoChanged() {
    final value = _controller.value;
    if (!_navigated &&
        value.isInitialized &&
        value.duration > Duration.zero &&
        value.position >=
            value.duration - const Duration(milliseconds: 120)) {
      _goNext();
    }
  }

  void _goNext() {
    if (!mounted || _navigated) return;
    _navigated = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder: (_, __, ___) => const AdminAuthGate(),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _controller.removeListener(_onVideoChanged);
    _controller.dispose();
    super.dispose();
  }

  Widget _fallbackLogo(double width, double height) {
    return SizedBox(
      width: width,
      height: height,
      child: Center(
        child: Image.asset(
          'assets/images/delhinightslogo.png',
          width: math.min(width * 0.62, 280),
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const Icon(
            Icons.restaurant,
            color: Color(0xFFC9A227),
            size: 96,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF173D2A),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final videoWidth = math.min(560.0, constraints.maxWidth - 32);
            final videoHeight = videoWidth * 360 / 560;
            return Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_videoFailed)
                      _fallbackLogo(videoWidth, videoHeight)
                    else if (_controller.value.isInitialized)
                      SizedBox(
                        width: videoWidth,
                        height: videoHeight,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: FittedBox(
                            fit: BoxFit.contain,
                            child: SizedBox(
                              width: _controller.value.size.width,
                              height: _controller.value.size.height,
                              child: VideoPlayer(_controller),
                            ),
                          ),
                        ),
                      )
                    else
                      _fallbackLogo(videoWidth, videoHeight),
                    const SizedBox(height: 28),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'DELHI NIGHTS',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Taste the Tradition',
                      style: TextStyle(
                        color: Color(0xFFC9A227),
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 42),
                    SizedBox(
                      width: 150,
                      child: LinearProgressIndicator(
                        minHeight: 4,
                        color: const Color(0xFFC9A227),
                        backgroundColor:
                            Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
