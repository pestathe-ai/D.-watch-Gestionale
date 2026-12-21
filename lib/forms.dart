import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'duplicates.dart';
import 'format.dart';
import 'models.dart';
import 'stats.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Acquisto in giacenza oppure pezzo della collezione (nuovo o da modificare).
class WatchForm extends StatefulWidget {
  final Watch? edit;
  final bool collection;
  const WatchForm({super.key, this.edit, this.collection = false});

  @override
  State<WatchForm> createState() => _WatchFormState();
}

class _WatchFormState extends State<WatchForm> {
  late final TextEditingController _name;
  late final TextEditingController _price;
  late final TextEditingController _estimated;
  late final TextEditingController _notes;
  late String _date;
  late String _collDate;
  late String _platform;
  String? _buyer;
  late final String _id;
  String? _newPhoto; // foto scelta, ancora da salvare
  bool _dropPhoto = false;

  @override
  void initState() {
    super.initState();
    final w = widget.edit;
    _id = w?.id ?? newId();
    _name = TextEditingController(text: w?.name ?? '');
    _price = TextEditingController(text: w == null ? '' : '${w.purchasePrice}');
    _estimated = TextEditingController(text: w?.estimatedValue == null ? '' : '${w!.estimatedValue}');
    _notes = TextEditingController(text: w?.notes ?? '');
    _date = w?.purchaseDate ?? todayIso();
    _collDate = w?.collectionDate ?? _date;
    _platform = w?.purchasePlatform ?? 'Vinted';
    _buyer = w?.buyerProfileId ?? (app.db.profiles.isNotEmpty ? app.db.profiles.first.id : null);
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _estimated.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final price = parseNum(_price.text);
    if (name.isEmpty) {
      toast(context, 'Inserisci il nome.');
      return;
    }
    if (price == null || price < 0) {
      toast(context, 'Inserisci un prezzo valido (anche 0).');
      return;
    }
    if (widget.edit == null) {
      final similar = similarWatches(
        app.db,
        Watch(id: '__nuovo', name: name, purchasePlatform: _platform, purchasePrice: price, purchaseDate: _date),
      );
      if (similar.isNotEmpty &&
          !await confirmDialog(
            context,
            'Sembra già presente:\n${similar.take(3).map((w) => '• ${describeWatch(w)}').join('\n')}\n\nSalvarlo comunque?',
            ok: 'Salva comunque',
          )) {
        return;
      }
      if (!mounted) return;
    }
    final est = parseNum(_estimated.text);
    final notes = _notes.text.trim();
    if (_newPhoto != null) {
      app.photos.save(_id, _newPhoto!).then((_) => app.refresh());
    } else if (_dropPhoto) {
      app.photos.remove(_id).then((_) => app.refresh());
    }
    app.mutate(() {
      final w = widget.edit;
      if (w != null) {
        w.name = name;
        w.purchasePrice = price;
        w.purchaseDate = _date;
        w.purchasePlatform = _platform;
        w.buyerProfileId = _buyer;
        if (widget.collection) {
          w.collectionDate = _collDate;
          w.estimatedValue = est;
          w.notes = notes.isEmpty ? null : notes;
        }
      } else {
        app.db.watches.add(Watch(
          id: _id,
          name: name,
          purchasePlatform: _platform,
          purchasePrice: price,
          buyerProfileId: _buyer,
          purchaseDate: _date,
          status: widget.collection ? stCollection : stStock,
          collectionDate: widget.collection ? _collDate : null,
          estimatedValue: widget.collection ? est : null,
          notes: widget.collection && notes.isNotEmpty ? notes : null,
        ));
      }
    });
    Navigator.pop(context);
  }

  Future<void> _pick(ImageSource source) async {
    try {
      // Il selettore riduce la foto a 640 px e la comprime: circa 50 KB.
      final x = await ImagePicker().pickImage(source: source, maxWidth: 640, maxHeight: 640, imageQuality: 70);
      if (x == null) return;
      setState(() {
        _newPhoto = x.path;
        _dropPhoto = false;
      });
    } catch (_) {
      if (mounted) toast(context, 'Non riesco ad aprire la foto.');
    }
  }

  Widget _photoRow(BuildContext context) {
    final t = context.tk;
    final saved = app.photos.fileFor(_id);
    final File? shown = _newPhoto != null ? File(_newPhoto!) : (_dropPhoto ? null : saved);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: t.field,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: t.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: shown == null
                ? Icon(Icons.photo_camera_outlined, color: t.muted)
                : Image.file(shown, fit: BoxFit.cover, cacheWidth: 216, errorBuilder: (_, __, ___) => Icon(Icons.broken_image_outlined, color: t.muted)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined, size: 18),
                  label: const Text('Scatta'),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: () => _pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text('Galleria'),
                ),
                if (shown != null)
                  TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                    onPressed: () => setState(() {
                      _newPhoto = null;
                      _dropPhoto = true;
                    }),
                    child: const Text('Rimuovi'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.edit == null;
    final title = widget.collection
        ? (isNew ? 'Nuovo pezzo in collezione' : 'Modifica pezzo')
        : (isNew ? 'Nuovo acquisto' : 'Modifica acquisto');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SheetTitle(title),
        _photoRow(context),
        textInput(_name, 'Orologio / descrizione'),
        textInput(_price, 'Costo di acquisto (€)', number: true),
        PlatformDropdown(label: 'Acquistato su', value: _platform, onChanged: (v) => setState(() => _platform = v)),
        ProfileDropdown(label: 'Profilo che ha acquistato', value: _buyer, onChanged: (v) => setState(() => _buyer = v)),
        DateField(label: 'Data di acquisto', value: _date, onChanged: (v) => setState(() => _date = v)),
        if (widget.collection) ...[
          DateField(label: 'In collezione dal', value: _collDate, onChanged: (v) => setState(() => _collDate = v)),
          textInput(_estimated, 'Valore stimato (€)', number: true),
          textInput(_notes, 'Note', lines: 4),
        ],
        const SizedBox(height: 4),
        SaveRow(onSave: _save),
      ],
    );
  }
}

/// Segna come venduto un acquisto (oppure modifica una vendita già registrata).
class SellForm extends StatefulWidget {
  final Watch watch;
  const SellForm({super.key, required this.watch});

  @override
  State<SellForm> createState() => _SellFormState();
}

class _SellFormState extends State<SellForm> {
  late final TextEditingController _price;
  late String _date;
  late String _platform;
  String? _seller;
  late bool _withExtras;

  @override
  void initState() {
    super.initState();
    final w = widget.watch;
    _withExtras = w.saleIncludesExtras;
    _price = TextEditingController(text: w.salePrice == null ? '' : '${w.salePrice}');
    _date = w.saleDate ?? todayIso();
    _platform = w.salePlatform ?? 'Vinted';
    _seller = w.sellerProfileId ?? w.buyerProfileId;
  }

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  void _save() {
    final price = parseNum(_price.text);
    if (price == null || price < 0) {
      toast(context, 'Inserisci il prezzo di vendita.');
      return;
    }
    app.mutate(() {
      final w = widget.watch;
      w.status = stSold;
      w.salePrice = price;
      w.salePlatform = _platform;
      w.sellerProfileId = _seller;
      w.saleDate = _date;
      w.saleIncludesExtras = expensesOf(app.db, w.id).isEmpty ? true : _withExtras;
    });
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.watch;
    final extras = allExpensesOf(app.db, w.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SheetTitle(w.isSold ? 'Modifica vendita' : 'Segna come venduto'),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(
            '${w.name}\nAcquistato a ${eur(w.purchasePrice)}'
            '${extras > 0 ? ' + ${eur(extras)} di spese collegate' : ''}',
          ),
        ),
        textInput(_price, 'Prezzo di vendita (€)', number: true),
        if (extras > 0) ...[
          Text('Cosa comprende la vendita?', style: TextStyle(fontWeight: FontWeight.w700, color: context.tk.ink)),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('Tutto')),
              ButtonSegment(value: false, label: Text('Solo l\'oggetto')),
            ],
            selected: {_withExtras},
            onSelectionChanged: (v) => setState(() => _withExtras = v.first),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 8, 2, 16),
            child: Text(
              _withExtras
                  ? 'Le spese collegate (${eur(extras)}) vengono tolte dal guadagno di questa vendita.'
                  : 'Le spese collegate (${eur(extras)}) non pesano su questa vendita: restano come spese generali, con la loro data.',
              style: TextStyle(fontSize: 12.5, color: context.tk.muted, height: 1.35),
            ),
          ),
        ],
        PlatformDropdown(label: 'Venduto su', value: _platform, onChanged: (v) => setState(() => _platform = v)),
        ProfileDropdown(label: 'Venduto dal profilo', value: _seller, onChanged: (v) => setState(() => _seller = v)),
        DateField(label: 'Data di vendita', value: _date, onChanged: (v) => setState(() => _date = v)),
        const SizedBox(height: 4),
        SaveRow(onSave: _save, label: w.isSold ? 'Salva' : 'Venduto'),
      ],
    );
  }
}

/// Vendita veloce: pezzo comprato e venduto senza passare dagli acquisti.
class QuickSaleForm extends StatefulWidget {
  const QuickSaleForm({super.key});

  @override
  State<QuickSaleForm> createState() => _QuickSaleFormState();
}

class _QuickSaleFormState extends State<QuickSaleForm> {
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _cost = TextEditingController(text: '0');
  String _date = todayIso();
  String _platform = 'Vinted';
  String? _seller = app.db.profiles.isNotEmpty ? app.db.profiles.first.id : null;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _cost.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final price = parseNum(_price.text);
    final cost = parseNum(_cost.text) ?? 0;
    if (name.isEmpty) {
      toast(context, 'Inserisci la descrizione.');
      return;
    }
    if (price == null || price < 0) {
      toast(context, 'Inserisci il prezzo di vendita.');
      return;
    }
    final similar = similarWatches(
      app.db,
      Watch(
        id: '__nuovo',
        name: name,
        purchasePrice: cost,
        purchaseDate: _date,
        status: stSold,
        salePrice: price,
        saleDate: _date,
      ),
    ).where((w) => w.isSold).toList();
    if (similar.isNotEmpty &&
        !await confirmDialog(
          context,
          'Sembra già presente:\n${similar.take(3).map((w) => '• ${describeWatch(w)}').join('\n')}\n\nSalvarla comunque?',
          ok: 'Salva comunque',
        )) {
      return;
    }
    if (!mounted) return;
    app.mutate(() {
      app.db.watches.add(Watch(
        id: newId(),
        name: name,
        purchasePlatform: 'Non specificato',
        purchasePrice: cost,
        buyerProfileId: _seller,
        purchaseDate: _date,
        status: stSold,
        salePlatform: _platform,
        salePrice: price,
        sellerProfileId: _seller,
        saleDate: _date,
      ));
    });
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SheetTitle('Vendita veloce'),
        textInput(_name, 'Descrizione'),
        textInput(_price, 'Prezzo di vendita (€)', number: true),
        textInput(_cost, 'Costo di acquisto (€, 0 se non lo ricordi)', number: true),
        PlatformDropdown(label: 'Venduto su', value: _platform, onChanged: (v) => setState(() => _platform = v)),
        ProfileDropdown(label: 'Profilo', value: _seller, onChanged: (v) => setState(() => _seller = v)),
        DateField(label: 'Data', value: _date, onChanged: (v) => setState(() => _date = v)),
        const SizedBox(height: 4),
        SaveRow(onSave: _save),
      ],
    );
  }
}

class ExpenseForm extends StatefulWidget {
  final Expense? edit;

  /// Orologio a cui collegare la spesa fin dall'inizio (dal menu del pezzo).
  final String? presetWatchId;
  const ExpenseForm({super.key, this.edit, this.presetWatchId});

  @override
  State<ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<ExpenseForm> {
  late final TextEditingController _desc;
  late final TextEditingController _amount;
  late String _date;
  String? _profile;
  String? _watchId;

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    _desc = TextEditingController(text: e?.desc ?? '');
    _amount = TextEditingController(text: e == null ? '' : '${e.amount}');
    _date = e?.date ?? todayIso();
    _watchId = e?.watchId ?? widget.presetWatchId;
    _profile = e?.profileId ?? _defaultProfile();
  }

  /// Per una spesa collegata a un orologio, di norma è il profilo che l'ha comprato.
  String? _defaultProfile() {
    if (_watchId != null) {
      for (final w in app.db.watches) {
        if (w.id == _watchId && w.buyerProfileId != null) return w.buyerProfileId;
      }
    }
    return app.db.profiles.isNotEmpty ? app.db.profiles.first.id : null;
  }

  @override
  void dispose() {
    _desc.dispose();
    _amount.dispose();
    super.dispose();
  }

  Watch? get _linked {
    if (_watchId == null) return null;
    for (final w in app.db.watches) {
      if (w.id == _watchId) return w;
    }
    return null;
  }

  Future<void> _pickWatch() async {
    final r = await openSheet<String>(context, const WatchPickerSheet());
    if (r != null) setState(() => _watchId = r.isEmpty ? null : r);
  }

  Future<void> _save() async {
    final desc = _desc.text.trim();
    final amount = parseNum(_amount.text);
    if (desc.isEmpty) {
      toast(context, 'Inserisci la descrizione.');
      return;
    }
    if (amount == null || amount < 0) {
      toast(context, 'Inserisci un importo valido.');
      return;
    }
    if (widget.edit == null) {
      final similar = similarExpenses(
        app.db,
        Expense(id: '__nuova', desc: desc, amount: amount, watchId: _watchId, profileId: _profile, date: _date),
      );
      if (similar.isNotEmpty &&
          !await confirmDialog(
            context,
            'Sembra già presente:\n${similar.take(3).map((e) => '• ${describeExpense(e)}').join('\n')}\n\nSalvarla comunque?',
            ok: 'Salva comunque',
          )) {
        return;
      }
      if (!mounted) return;
    }
    app.mutate(() {
      final e = widget.edit;
      if (e != null) {
        e.desc = desc;
        e.amount = amount;
        e.date = _date;
        e.profileId = _profile;
        e.watchId = _watchId;
      } else {
        app.db.expenses.add(Expense(
          id: newId(),
          desc: desc,
          amount: amount,
          watchId: _watchId,
          profileId: _profile,
          date: _date,
        ));
      }
    });
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final w = _linked;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SheetTitle(widget.edit == null ? 'Nuova spesa' : 'Modifica spesa'),
        textInput(_desc, 'Descrizione (cinturini, buste, boost...)'),
        textInput(_amount, 'Importo (€)', number: true),
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _pickWatch,
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: 'Orologio collegato (facoltativo)',
              suffixIcon: w == null
                  ? Icon(Icons.expand_more_rounded, color: t.muted)
                  : IconButton(
                      icon: Icon(Icons.close_rounded, color: t.muted),
                      tooltip: 'Scollega',
                      onPressed: () => setState(() => _watchId = null),
                    ),
            ),
            child: Text(w?.name ?? 'Nessuno: spesa generale', maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 14),
          child: Text(
            w == null
                ? 'Una spesa generale conta subito, nella data che scegli.'
                : 'Questa spesa conta solo quando vendi l\'orologio: viene tolta dal suo guadagno e compare nella vendita.',
            style: TextStyle(fontSize: 12, color: t.muted, height: 1.35),
          ),
        ),
        ProfileDropdown(label: 'Profilo', value: _profile, onChanged: (v) => setState(() => _profile = v)),
        DateField(label: 'Data', value: _date, onChanged: (v) => setState(() => _date = v)),
        const SizedBox(height: 4),
        SaveRow(onSave: _save),
      ],
    );
  }
}

/// Elenco con ricerca per scegliere l'orologio a cui collegare una spesa.
class WatchPickerSheet extends StatefulWidget {
  const WatchPickerSheet({super.key});

  @override
  State<WatchPickerSheet> createState() => _WatchPickerSheetState();
}

class _WatchPickerSheetState extends State<WatchPickerSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final t = context.tk;
    final q = _q.toLowerCase();
    final stock = app.db.watches.where((w) => w.isStock && w.name.toLowerCase().contains(q)).toList()
      ..sort((a, b) => b.purchaseDate.compareTo(a.purchaseDate));
    final sold = app.db.watches.where((w) => w.isSold && w.name.toLowerCase().contains(q)).toList()
      ..sort((a, b) => (b.saleDate ?? '').compareTo(a.saleDate ?? ''));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SheetTitle('Scegli l\'orologio'),
        TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(
            prefixIcon: Icon(Icons.search_rounded, color: t.muted),
            hintText: 'Cerca per nome',
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 380,
          child: ListView(
            children: [
              ListTile(
                leading: const Icon(Icons.link_off_rounded),
                title: const Text('Nessuno: spesa generale'),
                onTap: () => Navigator.pop(context, ''),
              ),
              if (stock.isNotEmpty) const SectionLabel('In giacenza'),
              for (final w in stock)
                ListTile(
                  title: Text(w.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${eur(w.purchasePrice)} · ${fmtDateShort(w.purchaseDate)}'),
                  onTap: () => Navigator.pop(context, w.id),
                ),
              if (sold.isNotEmpty) const SectionLabel('Già venduti'),
              for (final w in sold)
                ListTile(
                  title: Text(w.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('Venduto ${fmtDateShort(w.saleDate)} · ${eur(w.salePrice ?? 0)}'),
                  onTap: () => Navigator.pop(context, w.id),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

const List<String> kOrderStatuses = ['In transito', 'Consegnato', 'Problema'];

class RecoveryForm extends StatefulWidget {
  final Recovery? edit;
  final String? presetProfile;
  const RecoveryForm({super.key, this.edit, this.presetProfile});

  @override
  State<RecoveryForm> createState() => _RecoveryFormState();
}

class _RecoveryFormState extends State<RecoveryForm> {
  late final TextEditingController _desc;
  late final TextEditingController _amount;
  String? _profile;
  late String _date;

  @override
  void initState() {
    super.initState();
    final r = widget.edit;
    _desc = TextEditingController(text: r?.desc ?? '');
    _amount = TextEditingController(text: r == null ? '' : r.amount.toString().replaceAll('.', ','));
    _profile = r?.profileId ?? widget.presetProfile;
    _date = r?.date ?? todayIso();
  }

  @override
  void dispose() {
    _desc.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final amount = parseNum(_amount.text) ?? 0;
    if (amount <= 0) {
      toast(context, 'Inserisci un importo maggiore di zero.');
      return;
    }
    final desc = _desc.text.trim();
    app.mutate(() {
      final r = widget.edit;
      if (r != null) {
        r.desc = desc;
        r.amount = amount;
        r.profileId = _profile;
        r.date = _date;
      } else {
        app.db.recoveries.add(Recovery(id: newId(), desc: desc, amount: amount, profileId: _profile, date: _date));
      }
    });
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SheetTitle(widget.edit == null ? 'Nuovo fondo da recuperare' : 'Modifica fondo'),
        textInput(_amount, 'Importo (€)', number: true),
        textInput(_desc, 'Nota (facoltativa)'),
        ProfileDropdown(label: 'Account', value: _profile, onChanged: (v) => setState(() => _profile = v)),
        DateField(label: 'Data', value: _date, onChanged: (v) => setState(() => _date = v)),
        const SizedBox(height: 4),
        SaveRow(onSave: _save),
      ],
    );
  }
}

class OrderForm extends StatefulWidget {
  final Order? edit;
  const OrderForm({super.key, this.edit});

  @override
  State<OrderForm> createState() => _OrderFormState();
}

class _OrderFormState extends State<OrderForm> {
  late final TextEditingController _desc;
  late final TextEditingController _tracking;
  late final TextEditingController _link;
  late String _date;
  late String _status;

  @override
  void initState() {
    super.initState();
    final o = widget.edit;
    _desc = TextEditingController(text: o?.desc ?? '');
    _tracking = TextEditingController(text: o?.tracking ?? '');
    _link = TextEditingController(text: o?.link ?? '');
    _date = o?.date ?? todayIso();
    _status = o?.status ?? kOrderStatuses.first;
  }

  @override
  void dispose() {
    _desc.dispose();
    _tracking.dispose();
    _link.dispose();
    super.dispose();
  }

  void _save() {
    final desc = _desc.text.trim();
    if (desc.isEmpty) {
      toast(context, 'Inserisci la descrizione.');
      return;
    }
    app.mutate(() {
      final o = widget.edit;
      if (o != null) {
        o.desc = desc;
        o.tracking = _tracking.text.trim();
        o.link = _link.text.trim();
        o.status = _status;
        o.date = _date;
      } else {
        app.db.orders.add(Order(
          id: newId(),
          desc: desc,
          tracking: _tracking.text.trim(),
          link: _link.text.trim(),
          status: _status,
          date: _date,
        ));
      }
    });
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final statuses = [...kOrderStatuses];
    if (!statuses.contains(_status)) statuses.add(_status);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SheetTitle(widget.edit == null ? 'Nuovo ordine' : 'Modifica ordine'),
        textInput(_desc, 'Descrizione'),
        textInput(_tracking, 'Codice di tracking (facoltativo)'),
        textInput(_link, 'Link di tracciamento (facoltativo)', hint: 'https://...'),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            value: _status,
            isExpanded: true,
            borderRadius: BorderRadius.circular(16),
            decoration: const InputDecoration(labelText: 'Stato'),
            items: statuses.map((s) => DropdownMenuItem<String>(value: s, child: Text(s))).toList(),
            onChanged: (v) {
              if (v != null) setState(() => _status = v);
            },
          ),
        ),
        DateField(label: 'Data ordine', value: _date, onChanged: (v) => setState(() => _date = v)),
        const SizedBox(height: 4),
        SaveRow(onSave: _save),
      ],
    );
  }
}
