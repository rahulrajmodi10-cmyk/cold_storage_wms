import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Soft frost-gradient background with subtle decorative glows.
class AppBackground extends StatelessWidget {
  final Widget child;
  const AppBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppGradients.frost),
      child: Stack(
        children: [
          Positioned(
            top: -120,
            right: -90,
            child: IgnorePointer(
              child: Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [AppColors.sky.withValues(alpha: 0.15), AppColors.sky.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -140,
            left: -110,
            child: IgnorePointer(
              child: Container(
                width: 320,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [AppColors.teal.withValues(alpha: 0.11), AppColors.teal.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Elevated white panel with a soft border and subtle ambient shadow.
class SurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Gradient? gradient;
  final Color? color;
  final Border? border;
  final VoidCallback? onTap;
  final bool clip;

  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 20,
    this.gradient,
    this.color,
    this.border,
    this.onTap,
    this.clip = false,
  });

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? Colors.white,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: border ?? Border.all(color: AppColors.line),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.055),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: onTap == null
          ? (clip ? ClipRRect(borderRadius: BorderRadius.circular(radius), child: content) : content)
          : Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(radius),
                child: clip ? ClipRRect(borderRadius: BorderRadius.circular(radius), child: content) : content,
              ),
            ),
    );
  }
}

/// Brand lockup used on login and headers.
class BrandMark extends StatelessWidget {
  final double size;
  final bool dark;
  const BrandMark({super.key, this.size = 44, this.dark = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: dark ? AppGradients.brand : AppGradients.brand,
        borderRadius: BorderRadius.circular(size * 0.3),
        boxShadow: [
          BoxShadow(
            color: AppColors.teal.withValues(alpha: dark ? 0.4 : 0.25),
            blurRadius: size * 0.45,
            offset: Offset(0, size * 0.16),
          ),
        ],
      ),
      child: Icon(Icons.ac_unit_rounded, color: Colors.white, size: size * 0.52),
    );
  }
}

/// Rounded status capsule with optional leading dot/icon.
class StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final bool compact;

  const StatusPill(this.label, this.color, {super.key, this.icon, this.compact = false});

  factory StatusPill.forStatus(String status, {bool compact = false}) {
    final upper = status.toUpperCase();
    Color color;
    IconData icon;
    switch (upper) {
      case 'IN_STOCK':
      case 'ACTIVE':
      case 'COMPLETED':
      case 'APPROVED':
      case 'PAID':
      case 'OK':
        color = AppColors.success;
        icon = Icons.check_circle_rounded;
        break;
      case 'QUARANTINED':
      case 'REJECTED':
      case 'EXPIRED':
      case 'ERROR':
      case 'OVERDUE':
      case 'CRITICAL':
        color = AppColors.danger;
        icon = Icons.error_rounded;
        break;
      case 'PENDING':
      case 'SUBMITTED':
      case 'DRAFT':
      case 'WARNING':
      case 'PARTIAL':
        color = AppColors.warning;
        icon = Icons.schedule_rounded;
        break;
      case 'DISPATCHED':
      case 'IN_TRANSIT':
      case 'SHIPPED':
        color = AppColors.cyan;
        icon = Icons.local_shipping_rounded;
        break;
      default:
        color = AppColors.muted;
        icon = Icons.circle;
    }
    return StatusPill(upper.replaceAll('_', ' '), color, icon: icon, compact: compact);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9, vertical: compact ? 3 : 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 11 : 12, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: compact ? 10 : 11, fontWeight: FontWeight.w800, color: color, letterSpacing: 0.2),
            ),
          ),
        ],
      ),
    );
  }
}

/// Consistent section heading with optional subtitle and action.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const SectionHeader(this.title, {super.key, this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Soft gradient icon tile.
class AppIconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final bool filled;

  const AppIconTile(this.icon, this.color, {super.key, this.size = 44, this.filled = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled ? null : color.withValues(alpha: 0.11),
        gradient: filled ? LinearGradient(colors: [color, Color.lerp(color, Colors.black, 0.18) ?? color]) : null,
        borderRadius: BorderRadius.circular(size * 0.3),
        border: filled ? null : Border.all(color: color.withValues(alpha: 0.16)),
      ),
      child: Icon(icon, color: filled ? Colors.white : color, size: size * 0.5),
    );
  }
}

/// Primary call-to-action with brand gradient and loading state.
class PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final double height;

  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
    this.height = 52,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 160),
      opacity: enabled ? 1 : 0.55,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: AppGradients.brand,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: AppColors.teal.withValues(alpha: enabled ? 0.28 : 0),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ElevatedButton(
          onPressed: enabled ? onPressed : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: Colors.white,
            minimumSize: Size.fromHeight(height),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 0.2),
          ),
          child: loading
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[Icon(icon, size: 18, color: Colors.white), const SizedBox(width: 8)],
                      Text(label),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// Friendly inline feedback banner.
class InfoBanner extends StatelessWidget {
  final String message;
  final bool isError;
  final IconData? icon;

  const InfoBanner(this.message, {super.key, this.isError = false, this.icon});

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.danger : AppColors.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon ?? (isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded), color: color, size: 19),
          const SizedBox(width: 9),
          Expanded(
            child: Text(message, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.35, color: Color.lerp(color, Colors.black, 0.28))),
          ),
        ],
      ),
    );
  }
}

/// Empty state with icon, short guidance and optional action.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});

  @override
  Widget build(BuildContext context) {
    const verticalPadding = 24.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final minHeight = constraints.hasBoundedHeight
            ? (constraints.maxHeight - verticalPadding * 2).clamp(0.0, double.infinity)
            : 0.0;
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: verticalPadding),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      gradient: AppGradients.soft(AppColors.teal),
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.teal.withValues(alpha: 0.14)),
                    ),
                    child: Icon(icon, size: 28, color: AppColors.teal),
                  ),
                  const SizedBox(height: 14),
                  Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 15)),
                  const SizedBox(height: 5),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.5)),
                  ),
                  if (action != null) ...[const SizedBox(height: 16), action!],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Compact key metric card used on the home dashboard.
class StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final String? hint;

  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.onTap,
    this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(15),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              AppIconTile(icon, color, size: 38),
              const Spacer(),
              Icon(Icons.arrow_outward_rounded, size: 16, color: AppColors.muted.withValues(alpha: 0.55)),
            ],
          ),
          const SizedBox(height: 12),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: AppColors.ink)),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted)),
          if (hint != null) ...[
            const SizedBox(height: 3),
            Text(hint!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color)),
          ],
        ],
      ),
    );
  }
}
