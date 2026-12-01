import 'package:flutter/material.dart';

class EazzioMailBrandLogo extends StatelessWidget {
  final double height;

  const EazzioMailBrandLogo({super.key, this.height = 42});

  @override
  Widget build(BuildContext context) {
    // Try rendering image asset if bundled; fallback gracefully to crisp vector representation
    return Image.asset(
      'assets/images/eazzio_mail_logo.png',
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        return _buildVectorFallback();
      },
    );
  }

  Widget _buildVectorFallback() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // "eazzio"
        RichText(
          text: const TextSpan(
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.2,
              fontFamily: 'Roboto',
            ),
            children: [
              TextSpan(
                text: 'e',
                style: TextStyle(color: Color(0xFF003087)),
              ),
              TextSpan(
                text: '▲',
                style: TextStyle(
                  color: Color(0xFF00D494),
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                ),
              ),
              TextSpan(
                text: 'zzio',
                style: TextStyle(color: Color(0xFF003087)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 14),
        // "MAIL" with gradient
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            colors: [Color(0xFF00C9A7), Color(0xFF00B4D8)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ).createShader(bounds),
          child: const Text(
            'MΛIL',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w900,
              letterSpacing: 2.0,
              color: Colors.white,
              fontFamily: 'Roboto',
            ),
          ),
        ),
        const SizedBox(width: 8),
        // Envelope Icon with Gradient
        Container(
          width: 38,
          height: 28,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            gradient: const LinearGradient(
              colors: [Color(0xFF00B4D8), Color(0xFF00D494)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: const Icon(
            Icons.mail_outline_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
      ],
    );
  }
}
