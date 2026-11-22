import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_colors.dart';
import 'food_analysis_screen.dart';

class FoodAnalyzingScreen extends StatefulWidget {
  final Map<String, dynamic> foodData;
  final File? imageFile;
  final String source; // 'camera', 'gallery', 'barcode', 'manual'

  const FoodAnalyzingScreen({
    super.key,
    required this.foodData,
    this.imageFile,
    required this.source,
  });

  @override
  State<FoodAnalyzingScreen> createState() => _FoodAnalyzingScreenState();
}

class _FoodAnalyzingScreenState extends State<FoodAnalyzingScreen>
    with TickerProviderStateMixin {
  static const Duration _total = Duration(milliseconds: 3500);
  static const List<String> _steps = [
    'Yemek tanınıyor',
    'Besin değerleri hesaplanıyor',
    'Sağlık puanı oluşturuluyor',
  ];
  // Her adımın tamamlanma eşiği (ilerlemenin yüzdesi)
  static const List<double> _stepDone = [0.30, 0.65, 0.95];

  late final AnimationController _progress;
  late final AnimationController _spin;
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _progress = AnimationController(vsync: this, duration: _total)..forward();
    _spin = AnimationController(vsync: this, duration: const Duration(seconds: 2))
      ..repeat();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
      ..repeat(reverse: true);

    _progress.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => FoodAnalysisScreen(
              foodData: widget.foodData,
              imageFile: widget.imageFile,
              source: widget.source,
            ),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _progress.dispose();
    _spin.dispose();
    _pulse.dispose();
    super.dispose();
  }

  int get _currentStep {
    final v = _progress.value;
    for (var i = 0; i < _stepDone.length; i++) {
      if (v < _stepDone[i]) return i;
    }
    return _stepDone.length - 1;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final green = AppColors.primaryGreen;

    return Scaffold(
      // Maskot görseli beyaz zeminli olduğu için açık temada zemin beyaz
      backgroundColor: isDark ? AppColors.getBackground(context) : Colors.white,
      body: PopScope(
        canPop: false,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              children: [
                const Spacer(flex: 2),
                _buildPhoto(green),
                const SizedBox(height: 36),
                Text(
                  'Yemeğin inceleniyor',
                  style: GoogleFonts.inter(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: AppColors.getPrimaryText(context),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Yapay zekâ lezzetli detayları çözüyor',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    color: AppColors.getSecondaryText(context),
                  ),
                ),
                const SizedBox(height: 28),
                _buildSteps(green),
                const SizedBox(height: 24),
                _buildProgressBar(green),
                const Spacer(flex: 2),
                _buildMascot(isDark),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPhoto(Color green) {
    const double size = 220;
    return AnimatedBuilder(
      animation: Listenable.merge([_spin, _pulse]),
      builder: (context, _) {
        final pulse = Curves.easeInOut.transform(_pulse.value);
        return SizedBox(
          width: size + 60,
          height: size + 60,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Nefes alan hale
              Container(
                width: size + 20 + pulse * 36,
                height: size + 20 + pulse * 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: green.withOpacity(0.10 * (1 - pulse) + 0.03),
                ),
              ),
              // Dönen gradyan halka
              Transform.rotate(
                angle: _spin.value * 2 * math.pi,
                child: CustomPaint(
                  size: const Size(size + 14, size + 14),
                  painter: _RingPainter(green),
                ),
              ),
              // Fotoğraf + tarama çizgisi
              SizedBox(
                width: size,
                height: size,
                child: ClipOval(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      widget.imageFile != null
                          ? Image.file(
                              widget.imageFile!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => _photoFallback(green),
                            )
                          : _photoFallback(green),
                      Align(
                        alignment: Alignment(0, -1 + 2 * pulse),
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.white.withOpacity(0),
                                Colors.white.withOpacity(0.95),
                                Colors.white.withOpacity(0),
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: green.withOpacity(0.7),
                                blurRadius: 14,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _photoFallback(Color green) => Container(
        color: green.withOpacity(0.1),
        child: Icon(Icons.restaurant_menu, size: 90, color: green),
      );

  Widget _buildSteps(Color green) {
    return AnimatedBuilder(
      animation: _progress,
      builder: (context, _) {
        final current = _currentStep;
        final v = _progress.value;
        return Column(
          children: List.generate(_steps.length, (i) {
            final done = v >= _stepDone[i];
            final active = i == current && !done;
            final pending = !done && !active;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: done
                        ? Icon(Icons.check_circle_rounded, color: green, size: 24)
                        : active
                            ? Padding(
                                padding: const EdgeInsets.all(3),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: green,
                                ),
                              )
                            : Icon(
                                Icons.circle_outlined,
                                size: 22,
                                color: AppColors.getBorderDivider(context),
                              ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 250),
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: pending ? FontWeight.w400 : FontWeight.w600,
                        color: pending
                            ? AppColors.getSecondaryText(context).withOpacity(0.6)
                            : AppColors.getPrimaryText(context),
                      ),
                      child: Text(_steps[i]),
                    ),
                  ),
                ],
              ),
            );
          }),
        );
      },
    );
  }

  Widget _buildProgressBar(Color green) {
    return AnimatedBuilder(
      animation: _progress,
      builder: (context, _) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: LinearProgressIndicator(
          value: Curves.easeInOut.transform(_progress.value),
          minHeight: 6,
          backgroundColor: green.withOpacity(0.12),
          valueColor: AlwaysStoppedAnimation<Color>(green),
        ),
      ),
    );
  }

  Widget _buildMascot(bool isDark) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final bob = Curves.easeInOut.transform(_pulse.value) * -8;
        return Transform.translate(offset: Offset(0, bob), child: child);
      },
      child: Container(
        width: 110,
        height: 110,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: isDark
              ? null
              : [
                  BoxShadow(
                    color: AppColors.primaryGreen.withOpacity(0.12),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Image.asset(
              'lib/assets/images/ai_bibite_analyzing.png.jpg',
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Icon(
                Icons.psychology,
                size: 56,
                color: AppColors.primaryGreen,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final Color color;
  _RingPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: [color.withOpacity(0.0), color],
        stops: const [0.0, 1.0],
      ).createShader(rect);
    canvas.drawArc(rect.deflate(3), 0, 2 * math.pi, false, paint);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.color != color;
}
