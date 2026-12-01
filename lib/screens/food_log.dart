import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/foods.dart';
import '../logic/nutrition.dart';
import '../ui/kit.dart';

enum _Tab { search, recent, meals, quick }

class FoodLogScreen extends StatefulWidget {
  const FoodLogScreen({super.key, required this.date, required this.slot});
  final String date;
  final Slot slot;

  @override
  State<FoodLogScreen> createState() => _FoodLogScreenState();
}

class _FoodLogScreenState extends State<FoodLogScreen> {
  late Slot slot = widget.slot;
  _Tab tab = _Tab.search;
  final query = TextEditingController();
  List<Food> online = [], recent = [];
  List<SavedMeal> meals = [];
  bool searching = false;
  Timer? debounce;
  int searchId = 0;
  String? open;
  double qty = 1;
  final added = <(String, double)>[];
  String? error;
  final qName = TextEditingController(),
      qKcal = TextEditingController(),
      qP = TextEditingController(),
      qC = TextEditingController(),
      qF = TextEditingController();

  @override
  void initState() {
    super.initState();
    Repo.recentFoods().then((v) => mounted ? setState(() => recent = v) : null).catchError((_) => null);
    Repo.savedMeals().then((v) => mounted ? setState(() => meals = v) : null).catchError((_) => null);
  }

  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  void onQuery(String q) {
    setState(() => open = null);
    debounce?.cancel();
    if (q.trim().length < 2) {
      setState(() {
        online = [];
        searching = false;
      });
      return;
    }
    setState(() => searching = true);
    final id = ++searchId;
    debounce = Timer(const Duration(milliseconds: 400), () async {
      final r = await searchOnline(q);
      if (mounted && id == searchId) {
        setState(() {
          online = r;
          searching = false;
        });
      }
    });
  }

  Future<bool> add(List<Food> items, String name) async {
    setState(() => error = null);
    try {
      await Repo.addEntries(widget.date, slot, items);
      setState(() {
        added.add((name, Totals.of(items).kcal));
        open = null;
      });
      return true;
    } catch (e) {
      setState(() => error = errorText(e));
      return false;
    }
  }

  double n(TextEditingController t) => (double.tryParse(t.text.replaceAll(',', '.')) ?? 0).clamp(0, 100000).toDouble();

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final list = tab == _Tab.recent ? recent : [...searchStarter(query.text), ...online];
    final fromMacros = (n(qP) * 4 + n(qC) * 4 + n(qF) * 9).round();
    final typed = qKcal.text.trim().isEmpty ? null : n(qKcal).round();
    final quickKcal = typed ?? fromMacros;
    final quickNote = typed != null && fromMacros > 0 && (typed - fromMacros).abs() > 25
        ? 'Your macros add up to $fromMacros kcal — check your numbers'
        : typed != null
        ? 'Using the calories you entered'
        : 'From macros: 4 per g of protein and carbs, 9 per g of fat';
    final addedKcal = added.fold<double>(0, (a, x) => a + x.$2);

    return MxPage(
      footer: added.isEmpty
          ? null
          : Footer(
              child: RowX([
                Expanded(
                  child: Col([
                    Txt('${added.length} ${added.length == 1 ? 'item' : 'items'} added · ${fmtNum(addedKcal)} kcal', v: TV.bodyStrong, size: 14),
                    Txt(added.map((a) => a.$1).join(', '), v: TV.small, muted: true, maxLines: 1),
                  ], gap: 2),
                ),
                Btn('Done', height: 48, expand: false, onTap: () => context.pop()),
              ]),
            ),
      children: [
        Header(
          'Log food',
          subtitle: '${dayLabel(widget.date)} · adding to ${slot.label}',
          back: true,
          trailing: RoundButton(
            icon: Icons.qr_code_scanner_rounded,
            label: 'Scan a barcode',
            onTap: () async {
              await context.push('/food/scan?date=${widget.date}&slot=${slot.name}');
            },
          ),
        ),
        Row(
          children: [
            for (final (i, s) in Slot.values.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: ChipBtn(s.label, selected: s == slot, onTap: () => setState(() => slot = s)),
              ),
            ],
          ],
        ),
        Segmented(
          options: const [(_Tab.search, 'Search'), (_Tab.recent, 'Recent'), (_Tab.meals, 'My meals'), (_Tab.quick, 'Quick add')],
          value: tab,
          onChanged: (v) => setState(() {
            tab = v;
            open = null;
          }),
        ),
        ErrorNote(error),
        if (tab == _Tab.search)
          TextField(
            controller: query,
            onChanged: onQuery,
            textInputAction: TextInputAction.search,
            style: Txt.style(context, TV.body),
            decoration: InputDecoration(
              hintText: 'Search foods, e.g. rice, paneer',
              prefixIcon: Icon(Icons.search_rounded, color: c.muted),
              suffixIcon: searching
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : null,
              filled: true,
              fillColor: c.surface,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: c.line),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: c.accentInk, width: 2),
              ),
            ),
          ),
        if (tab == _Tab.search || tab == _Tab.recent) ...[
          Txt(
            tab == _Tab.recent
                ? 'Recently eaten'
                : query.text.trim().isEmpty
                ? 'Common foods'
                : '${list.length} results',
            v: TV.label,
            muted: true,
          ),
          for (final (i, f) in list.indexed) _foodCard(context, f, '${f.source}:${f.ref ?? f.name}:$i'),
          if (tab == _Tab.search && query.text.trim().length >= 2 && !searching && list.isEmpty)
            Box(
              child: Col([
                Txt('No match for “${query.text}”. Add it with your own numbers.', muted: true, align: TextAlign.center),
                Btn(
                  'Quick add “${query.text}”',
                  kind: BtnKind.strong,
                  height: 44,
                  onTap: () => setState(() {
                    qName.text = query.text;
                    tab = _Tab.quick;
                  }),
                ),
              ]),
            ),
          if (tab == _Tab.recent && list.isEmpty) const Txt('Foods you log will show up here.', muted: true),
        ],
        if (tab == _Tab.meals) ...[
          const Txt('Meals you eat often — add the whole thing in one tap. Save new ones from Meal details.', v: TV.small, muted: true),
          if (meals.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.line),
              ),
              child: const Txt('No saved meals yet. Open any meal and tap “Save as my meal”.', muted: true, align: TextAlign.center),
            ),
          for (final m in meals)
            Builder(
              builder: (context) {
                final tt = Totals.of(m.items);
                final done = added.any((a) => a.$1 == m.name);
                return Box(
                  child: Col([
                    RowX([
                      Expanded(
                        child: Col([Txt(m.name, v: TV.bodyStrong), Txt(m.items.map((i) => i.name).join(', '), v: TV.small, muted: true)], gap: 2),
                      ),
                      Txt('${fmtNum(tt.kcal)} kcal', v: TV.bodyStrong),
                    ], cross: CrossAxisAlignment.start),
                    RowX([
                      Expanded(child: Txt('P ${tt.protein.round()} g · C ${tt.carbs.round()} g · F ${tt.fat.round()} g', v: TV.small, muted: true)),
                      Btn(
                        done ? 'Added' : 'Add all',
                        kind: done ? BtnKind.secondary : BtnKind.primary,
                        height: 44,
                        expand: false,
                        onTap: () => add(m.items, m.name),
                      ),
                    ]),
                  ]),
                );
              },
            ),
        ],
        if (tab == _Tab.quick) ...[
          const Txt(
            'Know the numbers from a label or your own recipe? Enter them. Leave calories empty and we’ll work them out from the macros.',
            v: TV.small,
            muted: true,
          ),
          Field(label: 'Food name', controller: qName, hint: 'e.g. Home-made chicken biryani'),
          RowX([
            Expanded(
              child: Field(
                label: 'Calories',
                controller: qKcal,
                hint: 'optional',
                keyboard: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: Field(
                label: 'Protein (g)',
                controller: qP,
                hint: '0',
                keyboard: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ], gap: 10),
          RowX([
            Expanded(
              child: Field(
                label: 'Carbs (g)',
                controller: qC,
                hint: '0',
                keyboard: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: Field(
                label: 'Fat (g)',
                controller: qF,
                hint: '0',
                keyboard: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ], gap: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(16)),
            child: RowX([
              Col(
                [Txt('Total', v: TV.label, color: c.accentInk), Txt('$quickKcal kcal', v: TV.number, size: 22)],
                gap: 2,
                cross: CrossAxisAlignment.start,
              ),
              Expanded(
                child: Txt(quickNote, v: TV.small, align: TextAlign.right),
              ),
            ]),
          ),
          Btn(
            'Add to ${slot.label}',
            onTap: quickKcal <= 0
                ? null
                : () async {
                    final name = qName.text.trim().isEmpty ? 'Quick add' : qName.text.trim();
                    final ok = await add([
                      Food(source: 'custom', name: name, serving: 'Custom', kcal: quickKcal.toDouble(), protein: n(qP), carbs: n(qC), fat: n(qF)),
                    ], name);
                    if (ok) {
                      for (final t in [qName, qKcal, qP, qC, qF]) {
                        t.clear();
                      }
                      setState(() {});
                    }
                  },
          ),
        ],
      ],
    );
  }

  Widget _foodCard(BuildContext context, Food f, String key) {
    final c = context.mx;
    final isOpen = open == key;
    final source = f.source == 'off'
        ? ' · Open Food Facts'
        : f.source == 'usda'
        ? ' · USDA'
        : '';
    return Box(
      padding: EdgeInsets.zero,
      highlight: isOpen,
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() {
              open = isOpen ? null : key;
              qty = 1;
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: RowX([
                Expanded(
                  child: Col([
                    Txt(f.name, v: TV.bodyStrong, maxLines: 2),
                    Txt('${f.serving} · ${round(f.protein, 1)} g protein$source', v: TV.small, muted: true),
                  ], gap: 2),
                ),
                Txt('${fmtNum(f.kcal)} kcal', v: TV.bodyStrong, size: 14),
              ]),
            ),
          ),
          if (isOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Col([
                RowX([
                  const Expanded(child: Txt('Servings', v: TV.small, muted: true)),
                  SquareButton(label: 'Fewer servings', text: '−', size: 44, onTap: () => setState(() => qty = (qty - 0.25).clamp(0.25, 20))),
                  SizedBox(
                    width: 52,
                    child: Txt(round(qty, 2), v: TV.number, align: TextAlign.center),
                  ),
                  SquareButton(label: 'More servings', text: '+', size: 44, onTap: () => setState(() => qty = (qty + 0.25).clamp(0.25, 20))),
                ], gap: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    children: [
                      for (final m in [('kcal', f.kcal, 0), ('protein g', f.protein, 1), ('carbs g', f.carbs, 1), ('fat g', f.fat, 1)])
                        Expanded(
                          child: Col([
                            Txt(round(m.$2 * qty, m.$3), v: TV.bodyStrong, align: TextAlign.center),
                            Txt(m.$1, v: TV.small, size: 11, muted: true, align: TextAlign.center),
                          ], gap: 2),
                        ),
                    ],
                  ),
                ),
                Btn('Add to ${slot.label}', height: 48, onTap: () => add([f.withQty(qty)], f.name)),
              ]),
            ),
        ],
      ),
    );
  }
}
