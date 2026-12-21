import 'format.dart';
import 'models.dart';

/// Rilevamento dei doppioni. Serve solo ad avvisare: non cancella e non blocca nulla.

String _norm(String s) {
  const from = 'àáâäèéêëìíîïòóôöùúûü';
  const to = 'aaaaeeeeiiiioooouuuu';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

Set<String> _tokens(String s) => _norm(s).split(' ').where((t) => t.isNotEmpty).toSet();

double _jaccard(Set<String> a, Set<String> b) {
  if (a.isEmpty || b.isEmpty) return 0;
  return a.intersection(b).length / a.union(b).length;
}

bool _sameMoney(double a, double b) => (a - b).abs() < 0.005;

int? _daysApart(String? a, String? b) {
  final da = DateTime.tryParse(a ?? '');
  final db = DateTime.tryParse(b ?? '');
  if (da == null || db == null) return null;
  return da.difference(db).inDays.abs();
}

bool _sameDay(String? a, String? b, int tolerance) {
  final d = _daysApart(a, b);
  return d != null && d <= tolerance;
}

bool _similarName(String a, String b) {
  final na = _norm(a), nb = _norm(b);
  if (na.isEmpty || nb.isEmpty) return false;
  return na == nb || _jaccard(_tokens(a), _tokens(b)) >= 0.75;
}

/// Due pezzi che sembrano lo stesso: nome simile e, o stesso acquisto (prezzo, piattaforma e data),
/// oppure stessa vendita (prezzo e data).
bool watchesSimilar(Watch a, Watch b) {
  if (a.id == b.id || !_similarName(a.name, b.name)) return false;
  final platOk = a.purchasePlatform == b.purchasePlatform ||
      a.purchasePlatform == 'Non specificato' ||
      b.purchasePlatform == 'Non specificato';
  final samePurchase = _sameMoney(a.purchasePrice, b.purchasePrice) && platOk && _sameDay(a.purchaseDate, b.purchaseDate, 2);
  final sameSale = a.isSold &&
      b.isSold &&
      _sameMoney(a.salePrice ?? 0, b.salePrice ?? 0) &&
      _sameDay(a.saleDate, b.saleDate, 2);
  return samePurchase || sameSale;
}

/// Due spese che sembrano la stessa: stesso importo e stessa data, con descrizione simile o stesso orologio.
bool expensesSimilar(Expense a, Expense b) {
  if (a.id == b.id || !_sameMoney(a.amount, b.amount) || !_sameDay(a.date, b.date, 0)) return false;
  final sameWatch = a.watchId != null && a.watchId == b.watchId;
  final na = _norm(a.desc), nb = _norm(b.desc);
  final descOk = na == nb || na.isEmpty || nb.isEmpty || _jaccard(_tokens(a.desc), _tokens(b.desc)) >= 0.5;
  return descOk || sameWatch;
}

String pairKey(String a, String b) => a.compareTo(b) <= 0 ? '$a|$b' : '$b|$a';

/// Pezzi già presenti che somigliano a [candidate] (non ancora salvato).
List<Watch> similarWatches(Db db, Watch candidate) => db.watches.where((w) => watchesSimilar(w, candidate)).toList();

List<Expense> similarExpenses(Db db, Expense candidate) => db.expenses.where((e) => expensesSimilar(e, candidate)).toList();

/// Tutte le coppie di pezzi sospette, escluse quelle segnate "sono diversi".
List<(Watch, Watch)> duplicateWatches(Db db) {
  final skip = db.notDuplicates.toSet();
  final out = <(Watch, Watch)>[];
  final l = db.watches;
  for (var i = 0; i < l.length; i++) {
    for (var j = i + 1; j < l.length; j++) {
      if (watchesSimilar(l[i], l[j]) && !skip.contains(pairKey(l[i].id, l[j].id))) out.add((l[i], l[j]));
    }
  }
  return out;
}

List<(Expense, Expense)> duplicateExpenses(Db db) {
  final skip = db.notDuplicates.toSet();
  final out = <(Expense, Expense)>[];
  final l = db.expenses;
  for (var i = 0; i < l.length; i++) {
    for (var j = i + 1; j < l.length; j++) {
      if (expensesSimilar(l[i], l[j]) && !skip.contains(pairKey(l[i].id, l[j].id))) out.add((l[i], l[j]));
    }
  }
  return out;
}

/// Riga descrittiva di un pezzo, per l'avviso.
String describeWatch(Watch w) =>
    '${w.name} · ${eur(w.purchasePrice)} · ${fmtDateShort(w.purchaseDate)} · ${w.purchasePlatform}'
    '${w.isSold ? ' · venduto ${eur(w.salePrice ?? 0)}' : ''}';

String describeExpense(Expense e) => '${e.desc.isEmpty ? 'Spesa' : e.desc} · ${eur(e.amount)} · ${fmtDateShort(e.date)}';
