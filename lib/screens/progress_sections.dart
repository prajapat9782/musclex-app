import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../data/app_state.dart';
import '../data/repo.dart';
import '../logic/dates.dart';
import '../logic/nutrition.dart';
import '../logic/weight.dart';
import '../ui/kit.dart';
import '../ui/line_chart.dart';

// ---- weight -------------------------------------------------------------------

class WeightSection extends StatefulWidget {
  const WeightSection({super.key});

  @override
  State<WeightSection> createState() => WeightSectionState();
}

class WeightSectionState extends State<WeightSection> {
  List<(String, double)> all = [];
  WeightRange range = WeightRange.m3;
  bool loading = true, history = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final w = await Repo.weights();
      if (mounted) {
        setState(() {
          all = w;
          loading = false;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = errorText(e);
        });
      }
    }
  }

  Future<void> logWeight() async {
    final app = context.read<AppState>();
    final units = context.read<AppSettings>().units;
    final start = all.isNotEmpty ? all.last.$2 : (app.profile?.weightKg ?? 72);
    final saved = await showModalBottomSheet<(String, double)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.mx.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => _LogWeightSheet(startKg: start, units: units),
    );
    if (saved == null) return;
    try {
      await Repo.logWeight(saved.$1, saved.$2);
      // The newest weigh-in becomes the profile weight, so calorie targets follow it.
      final latest = all.isEmpty || saved.$1.compareTo(all.last.$1) >= 0;
      if (latest) await app.update((p) => p.weightKg = double.parse(saved.$2.toStringAsFixed(1)));
      await load();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    }
  }

  Future<void> remove((String, double) w) async {
    setState(() => all.remove(w));
    try {
      await Repo.deleteWeight(w.$1);
      if (all.isNotEmpty && mounted) await context.read<AppState>().update((p) => p.weightKg = all.last.$2);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
      load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    final p = context.watch<AppState>().profile;
    final units = context.watch<AppSettings>().units;
    if (p == null) return const SizedBox.shrink();
    final today = todayKey();
    final shown = inRange(all, range, today);
    final current = all.isNotEmpty ? all.last.$2 : p.weightKg;
    final change = shown.length >= 2 ? shown.last.$2 - shown.first.$2 : null;
    final progress = all.isEmpty ? null : goalProgress(start: all.first.$2, current: current, target: p.targetKg);
    final rate = weeklyRate(shown);
    double disp(double kg) => units == Units.imperial ? kg / kgPerLb : kg;

    return Box(
      child: Col([
        RowX([
          Expanded(
            child: Col([const Txt('Body weight', v: TV.label, muted: true), Txt(fmtWeight(current, units), v: TV.title, size: 32)], gap: 4),
          ),
          if (change != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(10)),
              child: Txt(
                '${change > 0
                    ? '+'
                    : change < 0
                    ? '−'
                    : ''}${fmtWeight(change.abs(), units)}',
                v: TV.small,
                color: c.accentInk,
              ),
            ),
        ], cross: CrossAxisAlignment.start),
        Segmented(options: [for (final r in WeightRange.values) (r, r.label)], value: range, onChanged: (r) => setState(() => range = r)),
        ErrorNote(error),
        if (loading)
          const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()))
        else if (shown.isEmpty)
          Container(
            height: 120,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.line),
            ),
            child: Txt(all.isEmpty ? 'Log your first weigh-in to start the chart.' : 'No weigh-ins in this range.', muted: true, align: TextAlign.center),
          )
        else ...[
          LineChart(
            points: [for (final w in shown) (fromKey(w.$1), disp(w.$2))],
            goal: disp(p.targetKg),
            color: c.accentInk,
            gridColor: c.line,
            goalColor: c.muted,
            label:
                'Weight chart: ${shown.length} weigh-ins from ${fmtWeight(shown.first.$2, units)} to ${fmtWeight(shown.last.$2, units)}. Goal ${fmtWeight(p.targetKg, units)}.',
          ),
          RowX([
            Expanded(child: Txt(DateFormat('d MMM').format(fromKey(shown.first.$1)), v: TV.small, size: 11, muted: true)),
            Txt('- - goal ${fmtWeight(p.targetKg, units)}', v: TV.small, size: 11, muted: true),
            Expanded(
              child: Txt(DateFormat('d MMM').format(fromKey(shown.last.$1)), v: TV.small, size: 11, muted: true, align: TextAlign.right),
            ),
          ]),
        ],
        if (progress != null) ...[
          RowX([
            Expanded(child: Txt('Goal · ${fmtWeight(p.targetKg, units)}', v: TV.small, muted: true)),
            Txt('${(progress * 100).round()}% there', v: TV.bodyStrong, size: 13),
          ]),
          Bar(value: progress),
        ],
        if (rate != null) Txt('Trend: ${rate >= 0 ? '+' : '−'}${fmtWeight(rate.abs(), units)} per week', v: TV.small, muted: true),
        RowX([
          Expanded(
            child: Btn('Log weight', icon: Icons.add_rounded, height: 48, onTap: logWeight),
          ),
          if (all.isNotEmpty)
            Expanded(
              child: Btn(history ? 'Hide history' : 'History', kind: BtnKind.secondary, height: 48, onTap: () => setState(() => history = !history)),
            ),
        ], gap: 10),
        if (history)
          for (final w in all.reversed.take(30))
            Dismissible(
              key: ValueKey('w${w.$1}'),
              direction: DismissDirection.endToStart,
              onDismissed: (_) => remove(w),
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 12),
                child: Icon(Icons.delete_outline_rounded, color: c.flame),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: RowX([Expanded(child: Txt(dayLabel(w.$1, long: true))), Txt(fmtWeight(w.$2, units), v: TV.bodyStrong)]),
              ),
            ),
        if (history) const Txt('Swipe a weigh-in left to delete it.', v: TV.small, muted: true),
      ]),
    );
  }
}

class _LogWeightSheet extends StatefulWidget {
  const _LogWeightSheet({required this.startKg, required this.units});
  final double startKg;
  final Units units;

  @override
  State<_LogWeightSheet> createState() => _LogWeightSheetState();
}

class _LogWeightSheetState extends State<_LogWeightSheet> {
  late double kg = widget.startKg;
  String date = todayKey();

  bool get imp => widget.units == Units.imperial;
  double get step => imp ? 0.2 * kgPerLb : 0.1;

  @override
  Widget build(BuildContext context) {
    final shown = imp ? (kg / kgPerLb).toStringAsFixed(1) : kg.toStringAsFixed(1);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.paddingOf(context).bottom),
      child: Col([
        const Txt('Log weight', v: TV.h2),
        Stepper2(
          label: 'Weight',
          value: shown,
          unit: imp ? 'lb' : 'kg',
          onDec: () => setState(() => kg = (kg - step).clamp(30, 300)),
          onInc: () => setState(() => kg = (kg + step).clamp(30, 300)),
        ),
        RowX([
          for (final d in [todayKey(), addDays(todayKey(), -1)])
            Expanded(
              child: ChipBtn(dayLabel(d), selected: date == d, onTap: () => setState(() => date = d)),
            ),
          Expanded(
            child: ChipBtn(
              date == todayKey() || date == addDays(todayKey(), -1) ? 'Other day' : DateFormat('d MMM').format(fromKey(date)),
              selected: date != todayKey() && date != addDays(todayKey(), -1),
              onTap: () async {
                final picked = await showDatePicker(context: context, initialDate: fromKey(date), firstDate: DateTime(2020), lastDate: DateTime.now());
                if (picked != null) setState(() => date = dayKey(picked));
              },
            ),
          ),
        ], gap: 8),
        const Txt('Tip: weigh yourself at the same time each day, ideally in the morning.', v: TV.small, muted: true),
        Btn('Save', onTap: () => Navigator.pop(context, (date, kg))),
      ]),
    );
  }
}

// ---- photos ---------------------------------------------------------------------

typedef Photo = ({String id, String date, String path, String url});

class PhotosSection extends StatefulWidget {
  const PhotosSection({super.key});

  @override
  State<PhotosSection> createState() => PhotosSectionState();
}

class PhotosSectionState extends State<PhotosSection> {
  List<Photo> photos = [];
  bool loading = true, uploading = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final p = await Repo.photos();
      if (mounted) {
        setState(() {
          photos = p;
          loading = false;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = errorText(e);
        });
      }
    }
  }

  Future<void> add() async {
    final source = kIsWeb
        ? ImageSource.gallery
        : await showModalBottomSheet<ImageSource>(
            context: context,
            backgroundColor: context.mx.bg,
            builder: (context) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Col([
                  const Txt('Add a progress photo', v: TV.h2),
                  const Txt('Photos are private. Only you can see them.', v: TV.small, muted: true),
                  Btn('Take photo', icon: Icons.photo_camera_outlined, onTap: () => Navigator.pop(context, ImageSource.camera)),
                  Btn(
                    'Choose from library',
                    kind: BtnKind.secondary,
                    icon: Icons.photo_library_outlined,
                    onTap: () => Navigator.pop(context, ImageSource.gallery),
                  ),
                ]),
              ),
            ),
          );
    if (source == null) return;
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1440, maxHeight: 1440, imageQuality: 82);
    if (file == null) return;
    setState(() => uploading = true);
    try {
      final bytes = await file.readAsBytes();
      final type = file.mimeType ?? (file.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
      await Repo.addPhoto(bytes, todayKey(), contentType: type);
      await load();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    }
    if (mounted) setState(() => uploading = false);
  }

  Future<void> open(Photo p) async {
    final deleted = await Navigator.of(context).push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _PhotoView(photo: p)));
    if (deleted == true) load();
  }

  void compare() => Navigator.of(context).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _CompareView(first: photos.last, latest: photos.first),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    return Col([
      RowX([
        const Expanded(child: Txt('Progress photos', v: TV.h2)),
        if (photos.length >= 2)
          TextButton(
            onPressed: compare,
            child: Txt('Compare', v: TV.bodyStrong, color: c.accentInk),
          ),
      ]),
      ErrorNote(error),
      if (loading)
        const Center(child: CircularProgressIndicator())
      else
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 3 / 4,
          children: [
            Semantics(
              button: true,
              label: 'Add progress photo',
              excludeSemantics: true,
              child: Material(
                color: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: c.line, width: 2),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: uploading ? null : add,
                  child: Center(child: uploading ? const CircularProgressIndicator() : Icon(Icons.add_a_photo_outlined, color: c.muted)),
                ),
              ),
            ),
            for (final p in photos)
              Semantics(
                button: true,
                label: 'Progress photo from ${dayLabel(p.date, long: true)}',
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => open(p),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.network(
                          p.url,
                          fit: BoxFit.cover,
                          loadingBuilder: (_, child, progress) => progress == null ? child : ColoredBox(color: c.surface2),
                          errorBuilder: (_, _, _) => ColoredBox(
                            color: c.surface2,
                            child: Icon(Icons.broken_image_outlined, color: c.muted),
                          ),
                        ),
                        Positioned(
                          left: 6,
                          bottom: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                            child: Txt(DateFormat('d MMM').format(fromKey(p.date)), v: TV.small, size: 11, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      if (!loading && photos.isEmpty) const Txt('Take a photo every few weeks in the same spot and light. Only you can see them.', v: TV.small, muted: true),
    ]);
  }
}

class _PhotoView extends StatelessWidget {
  const _PhotoView({required this.photo});
  final Photo photo;

  @override
  Widget build(BuildContext context) {
    Future<void> delete() async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete this photo?'),
          content: const Text('It will be removed from your account for good.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
          ],
        ),
      );
      if (ok != true) return;
      try {
        await Repo.deletePhoto(photo.id, photo.path);
        if (context.mounted) Navigator.pop(context, true);
      } catch (e) {
        if (context.mounted) showSnack(context, errorText(e));
      }
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(dayLabel(photo.date, long: true)),
        actions: [IconButton(tooltip: 'Delete photo', onPressed: delete, icon: const Icon(Icons.delete_outline_rounded))],
      ),
      body: InteractiveViewer(
        child: Center(child: Image.network(photo.url, fit: BoxFit.contain)),
      ),
    );
  }
}

class _CompareView extends StatelessWidget {
  const _CompareView({required this.first, required this.latest});
  final Photo first, latest;

  @override
  Widget build(BuildContext context) {
    final days = fromKey(latest.date).difference(fromKey(first.date)).inDays;
    Widget side(Photo p, String label) => Expanded(
      child: Column(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.network(p.url, fit: BoxFit.cover, width: double.infinity),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          Text(DateFormat('d MMM y').format(fromKey(p.date)), style: const TextStyle(color: Colors.white70)),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text(days > 0 ? '$days days apart' : 'Compare')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [side(first, 'First'), const SizedBox(width: 12), side(latest, 'Latest')]),
        ),
      ),
    );
  }
}
