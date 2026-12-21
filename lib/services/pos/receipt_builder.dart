import '../../core/money.dart';
import '../../core/quantity.dart';
import '../../database/app_database.dart';
import '../../repositories/sales_repository.dart';

/// Builds a plain-text receipt that fits 58 mm (32 chars) or 80 mm (48 chars)
/// paper. The same text is used for the on-screen preview now and for the
/// Bluetooth printer in Stage 4. It uses "PHP" instead of the peso sign
/// because many thermal printers cannot print it.
///
/// This is an ordinary store receipt, NOT a BIR-registered invoice.
class ReceiptBuilder {
  ReceiptBuilder._();

  static String build(SaleWithItems data, StoreProfile? store, {int width = 32}) {
    final sale = data.sale;
    final b = StringBuffer();
    String center(String s) {
      if (s.length >= width) return s;
      return ' ' * ((width - s.length) ~/ 2) + s;
    }

    String lr(String l, String r) {
      final space = width - l.length - r.length;
      if (space < 1) return '$l $r';
      return l + ' ' * space + r;
    }

    String rule() => '-' * width;

    List<String> wrap(String s) {
      final out = <String>[];
      for (final raw in s.split('\n')) {
        var t = raw.trim();
        while (t.length > width) {
          var cut = t.lastIndexOf(' ', width);
          if (cut <= 0) cut = width;
          out.add(t.substring(0, cut));
          t = t.substring(cut).trim();
        }
        if (t.isNotEmpty) out.add(t);
      }
      return out;
    }

    b.writeln(center('KAPITAN POS'));
    if (store != null) {
      for (final l in wrap(store.storeName.toUpperCase())) {
        b.writeln(center(l));
      }
      final addr = [
        store.houseNumber,
        store.street,
        store.barangay,
        store.municipality,
        store.province,
      ].where((e) => e.trim().isNotEmpty).join(', ');
      for (final l in wrap(addr)) {
        b.writeln(center(l));
      }
      if (store.mobile.isNotEmpty) b.writeln(center(store.mobile));
      for (final l in wrap(store.receiptHeader)) {
        b.writeln(center(l));
      }
      if (store.tin.isNotEmpty) b.writeln(center('TIN: ${store.tin}'));
    }
    b.writeln(rule());
    b.writeln('Receipt No: ${sale.receiptNo}');
    final d = sale.createdAt;
    b.writeln('Date: ${_date(d)}');
    b.writeln('Time: ${_time(d)}');
    if (sale.cashierName.isNotEmpty) b.writeln('Cashier: ${sale.cashierName}');
    b.writeln(rule());

    for (final i in data.items) {
      for (final l in wrap(i.productName)) {
        b.writeln(l);
      }
      final qty = Qty.format(i.qtyMilli) +
          (i.packName.isEmpty ? '' : ' ${i.unit.toLowerCase()}');
      b.writeln(lr('  $qty x ${_peso(i.unitPriceCents)}', _plain(i.lineTotalCents + i.discountCents)));
      if (i.discountCents > 0) {
        b.writeln(lr('  Discount', '-${_plain(i.discountCents)}'));
      }
    }
    b.writeln(rule());
    final lineDiscounts = data.items.fold<int>(0, (s, i) => s + i.discountCents);
    final cartDiscount = sale.discountCents - lineDiscounts;
    b.writeln(lr('Subtotal:', _plain(sale.subtotalCents)));
    if (sale.discountCents > 0) {
      if (lineDiscounts > 0) b.writeln(lr('Item discounts:', '-${_plain(lineDiscounts)}'));
      if (cartDiscount > 0) b.writeln(lr('Sale discount:', '-${_plain(cartDiscount)}'));
    }
    b.writeln(lr('TOTAL:', _plain(sale.totalCents)));
    b.writeln();
    if (sale.paymentMethod == 'Cash') {
      b.writeln(lr('Cash:', _plain(sale.receivedCents)));
      b.writeln(lr('Change:', _plain(sale.changeCents)));
    } else {
      b.writeln(lr('Paid:', _plain(sale.receivedCents)));
    }
    b.writeln(rule());
    b.writeln('Payment: ${sale.paymentMethod.toUpperCase()}');
    if (sale.paymentMethod != 'Cash') {
      b.writeln('(manually recorded)');
    }
    b.writeln();
    final footer = (store?.receiptFooter.trim().isNotEmpty ?? false)
        ? store!.receiptFooter
        : 'Thank you for shopping!';
    for (final l in wrap(footer)) {
      b.writeln(center(l));
    }
    b.writeln();
    b.writeln(center('Powered by KAPITAN POS'));
    b.writeln(rule());
    return b.toString();
  }

  /// "56.00" style text for the change shown after a sale.
  static String changeText(Sale sale) => Money.format(sale.changeCents);

  static String _plain(int cents) => Money.format(cents, symbol: '');
  static String _peso(int cents) => Money.formatPlain(cents).trim();

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December'
  ];

  static String _date(DateTime d) => '${_months[d.month - 1]} ${d.day}, ${d.year}';

  static String _time(DateTime d) {
    final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final ap = d.hour >= 12 ? 'PM' : 'AM';
    return '$h12:${d.minute.toString().padLeft(2, '0')} $ap';
  }
}
