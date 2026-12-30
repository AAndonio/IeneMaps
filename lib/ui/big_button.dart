import 'package:material_ui/material_ui.dart';

/// Pulsante da 68 px, utilizzabile con i guanti.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.active = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: Material(
      color: active ? const Color(0xFFFFB300) : const Color(0xE6141414),
      borderRadius: BorderRadius.circular(18),
      elevation: 4,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onPressed,
        child: SizedBox.square(
          dimension: 68,
          child: Icon(
            icon,
            size: 36,
            color: active ? Colors.black : Colors.white,
          ),
        ),
      ),
    ),
  );
}
