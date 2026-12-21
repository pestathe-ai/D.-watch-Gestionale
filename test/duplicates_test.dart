import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:d_watch_gestionale/duplicates.dart';
import 'package:d_watch_gestionale/models.dart';

Watch w(String id, String name, double price, String date, {String plat = 'Vinted'}) =>
    Watch(id: id, name: name, purchasePrice: price, purchaseDate: date, purchasePlatform: plat);

void main() {
  test('pezzi: stesso acquisto = doppione, altrimenti no', () {
    final a = w('a', 'Seiko 5', 30, '2026-09-21');
    expect(watchesSimilar(a, w('b', ' seiko  5 ', 30, '2026-09-22')), true); // maiuscole, spazi, 1 giorno
    expect(watchesSimilar(a, w('c', 'Seiko 5', 35, '2026-09-21')), false); // prezzo diverso
    expect(watchesSimilar(a, w('d', 'Seiko 5', 30, '2026-10-21')), false); // data lontana
    expect(watchesSimilar(a, w('e', 'Seiko 5', 30, '2026-09-21', plat: 'eBay')), false); // altra piattaforma
    expect(watchesSimilar(a, w('f', 'Casio F-91W', 30, '2026-09-21')), false); // altro nome
    expect(watchesSimilar(a, a), false);
  });

  test('vendita registrata due volte come due pezzi', () {
    Watch sold(String id, double cost) => Watch(
        id: id, name: 'Citizen', purchasePrice: cost, purchaseDate: '2026-05-01', status: stSold,
        purchasePlatform: 'Non specificato', salePrice: 60, saleDate: '2026-06-10');
    expect(watchesSimilar(sold('a', 0), sold('b', 25)), true);
  });

  test('spese: stesso importo, giorno e descrizione', () {
    Expense e(String id, String d, double a, String date, {String? wid}) =>
        Expense(id: id, desc: d, amount: a, date: date, watchId: wid);
    expect(expensesSimilar(e('1', 'Cinturino', 10, '2026-02-02'), e('2', 'cinturino', 10, '2026-02-02')), true);
    expect(expensesSimilar(e('1', 'Cinturino', 10, '2026-02-02'), e('2', 'Buste', 10, '2026-02-02')), false);
    expect(expensesSimilar(e('1', 'Cinturino', 10, '2026-02-02'), e('2', 'Cinturino', 12, '2026-02-02')), false);
    expect(expensesSimilar(e('1', 'Boost', 6, '2026-02-02', wid: 'w'), e('2', 'Promozione', 6, '2026-02-02', wid: 'w')), true);
  });

  test('"sono diversi" si ricorda, anche nel backup', () {
    final db = Db(watches: [w('a', 'Seiko 5', 30, '2026-09-21'), w('b', 'Seiko 5', 30, '2026-09-21')]);
    expect(duplicateWatches(db).length, 1);
    db.notDuplicates.add(pairKey('b', 'a'));
    expect(duplicateWatches(db), isEmpty);
    final back = Db.fromJson(jsonDecode(jsonEncode(db.toJson())) as Map<String, dynamic>);
    expect(duplicateWatches(back), isEmpty);
  });
}
