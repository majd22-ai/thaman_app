import 'package:flutter/widgets.dart';
import 'product_service.dart';

class SessionScope extends InheritedNotifier<ProductService> {
  const SessionScope({
    super.key,
    required ProductService service,
    required super.child,
  }) : super(notifier: service);
  static ProductService of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}
