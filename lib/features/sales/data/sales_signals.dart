import 'package:flutter/foundation.dart';

/// Ticks when a sales order changed somewhere (socket "update" with update_type "sales_orders", or a sales push
/// received while the app is open). Open sales screens listen and reload.
class SalesSignals extends ChangeNotifier {
  SalesSignals._();
  static final SalesSignals instance = SalesSignals._();

  static const updateType = 'sales_orders';

  int tick = 0;

  void bump() {
    tick++;
    notifyListeners();
  }
}
