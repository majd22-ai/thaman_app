import 'package:flutter/material.dart';
import 'ui_helpers.dart';

class DraftGuard extends StatefulWidget {
  final bool dirty, enabled;
  final Widget child;
  const DraftGuard({
    super.key,
    required this.dirty,
    required this.enabled,
    required this.child,
  });
  @override
  State<DraftGuard> createState() => _DraftGuardState();
}

class _DraftGuardState extends State<DraftGuard> {
  bool _allow = false, _asking = false;
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _allow || !widget.dirty || !widget.enabled,
    onPopInvokedWithResult: (didPop, result) async {
      if (didPop || _asking) return;
      _asking = true;
      final leave = await allowDiscard(context, widget.dirty, widget.enabled);
      _asking = false;
      if (!mounted || !leave) return;
      setState(() => _allow = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    },
    child: widget.child,
  );
}
