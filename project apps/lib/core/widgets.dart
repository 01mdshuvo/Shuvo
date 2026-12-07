import 'package:flutter/material.dart';
import 'app_theme.dart';

class GlowBackground extends StatelessWidget {
  final Widget child;
  const GlowBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(-0.7, -1.0),
          radius: 1.4,
          colors: [p.glow, p.bg],
          stops: const [0.0, 0.7],
        ),
      ),
      child: child,
    );
  }
}

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.color});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? p.card,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: p.outline),
      ),
      child: child,
    );
  }
}

class ComingSoon extends StatelessWidget {
  final String title;
  final String step;
  const ComingSoon({super.key, required this.title, required this.step});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Align(
          alignment: Alignment.topLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              Text(title, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text('এই স্ক্রিন $step-এ যোগ হবে।', style: TextStyle(color: p.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

Future<int?> pickMinutes(BuildContext context, int initial) async {
  final t = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: (initial ~/ 60) % 24, minute: initial % 60),
  );
  return t == null ? null : t.hour * 60 + t.minute;
}

class ValueTile extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onTap;
  final IconData? icon;
  const ValueTile({super.key, required this.label, required this.value, this.onTap, this.icon});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.outline),
        ),
        child: Row(children: [
          if (icon != null) ...[Icon(icon, color: p.accent, size: 20), const SizedBox(width: 12)],
          Expanded(child: Text(label)),
          Text(value, style: TextStyle(color: p.accent, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}

class StepperTile extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  const StepperTile({super.key, required this.label, required this.value, required this.onMinus, required this.onPlus});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.outline),
      ),
      child: Row(children: [
        const SizedBox(width: 8),
        Expanded(child: Text(label)),
        IconButton(onPressed: onMinus, icon: const Icon(Icons.remove_circle_outline_rounded)),
        SizedBox(width: 64, child: Text(value, textAlign: TextAlign.center, style: TextStyle(color: p.accent, fontWeight: FontWeight.w700))),
        IconButton(onPressed: onPlus, icon: const Icon(Icons.add_circle_outline_rounded)),
      ]),
    );
  }
}

class StatusRow extends StatelessWidget {
  final String label;
  final bool ok;
  final String fixLabel;
  final VoidCallback onFix;
  const StatusRow({super.key, required this.label, required this.ok, required this.fixLabel, required this.onFix});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Icon(ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: ok ? p.accent : AppColors.danger, size: 22),
        const SizedBox(width: 10),
        Expanded(child: Text(label)),
        if (!ok) TextButton(onPressed: onFix, child: Text(fixLabel)),
      ]),
    );
  }
}

IconData categoryIcon(String c) {
  switch (c) {
    case 'business':
      return Icons.work_rounded;
    case 'office':
      return Icons.business_rounded;
    case 'prayer':
      return Icons.mosque_rounded;
    case 'gym':
      return Icons.fitness_center_rounded;
    case 'food':
      return Icons.restaurant_rounded;
    case 'sleep':
      return Icons.bedtime_rounded;
    case 'health':
      return Icons.favorite_rounded;
    case 'wife':
      return Icons.favorite_border_rounded;
    case 'personal':
      return Icons.person_rounded;
    default:
      return Icons.circle_outlined;
  }
}
