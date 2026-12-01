import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../app/theme.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../logic/foods.dart';
import '../logic/nutrition.dart';
import '../ui/kit.dart';

enum _Phase { scanning, looking, found, notFound, added }

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, required this.date, required this.slot});
  final String date;
  final Slot slot;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final controller = MobileScannerController(
    formats: const [BarcodeFormat.ean13, BarcodeFormat.ean8, BarcodeFormat.upcA, BarcodeFormat.upcE],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  _Phase phase = _Phase.scanning;
  bool manual = false;
  final code = TextEditingController();
  Food? food;
  double qty = 1;
  String? error;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> lookup(String barcode) async {
    if (phase != _Phase.scanning) return;
    setState(() {
      phase = _Phase.looking;
      code.text = barcode;
      error = null;
    });
    await controller.stop();
    try {
      final f = await lookupBarcode(barcode);
      setState(() {
        food = f;
        qty = 1;
        phase = f == null ? _Phase.notFound : _Phase.found;
      });
    } catch (_) {
      setState(() {
        error = 'Could not reach the food database. Check your connection.';
        phase = _Phase.notFound;
      });
    }
  }

  Future<void> rescan() async {
    setState(() {
      food = null;
      code.clear();
      manual = false;
      phase = _Phase.scanning;
    });
    await controller.start();
  }

  Future<void> add() async {
    try {
      await Repo.addEntries(widget.date, widget.slot, [food!.withQty(qty)]);
      setState(() => phase = _Phase.added);
    } catch (e) {
      setState(() => error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mx;
    const light = Color(0xFFF2F2EE);
    return Scaffold(
      backgroundColor: const Color(0xFF0B0C0A),
      body: Stack(
        children: [
          if (!manual)
            Positioned.fill(
              child: MobileScanner(
                controller: controller,
                onDetect: (capture) {
                  final v = capture.barcodes.firstOrNull?.rawValue;
                  if (v != null) lookup(v);
                },
                errorBuilder: (context, e) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Txt(
                      e.errorCode == MobileScannerErrorCode.permissionDenied
                          ? 'Allow camera access in Settings to scan barcodes, or enter the number below.'
                          : 'The camera isn’t available. Enter the barcode number below.',
                      color: light,
                      align: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: RowX([
                    RoundButton(icon: Icons.close_rounded, label: 'Close scanner', onTap: () => context.pop()),
                    Expanded(
                      child: Col(
                        [
                          const Txt('Scan barcode', v: TV.h2, color: light, align: TextAlign.center),
                          Txt('Adding to ${widget.slot.label}', v: TV.small, color: const Color(0xFFB7BAB0), align: TextAlign.center),
                        ],
                        gap: 2,
                        cross: CrossAxisAlignment.center,
                      ),
                    ),
                    ValueListenableBuilder(
                      valueListenable: controller,
                      builder: (context, state, _) => RoundButton(
                        icon: state.torchState == TorchState.on ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded,
                        label: 'Flashlight',
                        filled: state.torchState == TorchState.on,
                        onTap: () => controller.toggleTorch(),
                      ),
                    ),
                  ]),
                ),
                Expanded(
                  child: Center(
                    child: manual
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Col([
                              const Txt('Type the number printed under the barcode', color: light, align: TextAlign.center),
                              RowX([
                                Expanded(
                                  child: TextField(
                                    controller: code,
                                    keyboardType: TextInputType.number,
                                    onChanged: (_) => setState(() {}),
                                    style: const TextStyle(color: light, fontSize: 16),
                                    decoration: InputDecoration(
                                      hintText: 'Barcode number',
                                      hintStyle: const TextStyle(color: Color(0xFF8A8D84)),
                                      filled: true,
                                      fillColor: Colors.white.withValues(alpha: 0.08),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                  ),
                                ),
                                Btn('Look up', expand: false, height: 52, onTap: code.text.length >= 8 ? () => lookup(code.text) : null),
                              ], gap: 8),
                            ]),
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 300,
                                height: 190,
                                decoration: BoxDecoration(
                                  border: Border.all(color: c.accent, width: 4),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                              ),
                              const SizedBox(height: 20),
                              const Txt('Line up the barcode inside the frame', color: Color(0xFFD5D8CE)),
                            ],
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 28),
                  child: OutlinedButton(
                    onPressed: () async {
                      setState(() => manual = !manual);
                      manual ? await controller.stop() : await controller.start();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: light,
                      minimumSize: const Size(0, 48),
                      side: const BorderSide(color: Color(0x40FFFFFF)),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(manual ? 'Use camera instead' : 'Enter barcode manually'),
                  ),
                ),
              ],
            ),
          ),
          if (phase != _Phase.scanning)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black54,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: double.infinity,
                    padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + MediaQuery.paddingOf(context).bottom),
                    decoration: BoxDecoration(
                      color: c.bg,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                    ),
                    child: _sheet(context),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sheet(BuildContext context) {
    final c = context.mx;
    if (phase == _Phase.looking) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: RowX([const CircularProgressIndicator(), Txt('Looking up ${code.text}…', muted: true)], main: MainAxisAlignment.center),
      );
    }
    if (phase == _Phase.notFound) {
      return Col([
        const Txt('Product not found', v: TV.h2),
        Txt(error ?? 'Barcode ${code.text} isn’t in Open Food Facts yet. You can add it with Quick add.', muted: true),
        RowX([
          Expanded(
            child: Btn('Scan again', kind: BtnKind.secondary, onTap: rescan),
          ),
          Expanded(child: Btn('Quick add', onTap: () => context.pushReplacement('/food/log?date=${widget.date}&slot=${widget.slot.name}'))),
        ], gap: 10),
      ]);
    }
    final f = food!;
    final added = phase == _Phase.added;
    return Col([
      Col([
        Txt(added ? 'Added' : 'Product found', v: TV.label, color: c.accentInk),
        Txt(f.name, v: TV.h2),
        Txt('Barcode ${code.text} · per ${f.serving}', v: TV.small, muted: true),
      ], gap: 2),
      Box(
        padding: const EdgeInsets.all(12),
        radius: 14,
        child: Row(
          children: [
            for (final m in [('kcal', f.kcal, 0), ('protein g', f.protein, 1), ('carbs g', f.carbs, 1), ('fat g', f.fat, 1)])
              Expanded(
                child: Col([
                  Txt(round(m.$2 * qty, m.$3), v: TV.number, size: 18, align: TextAlign.center),
                  Txt(m.$1, v: TV.small, size: 11, muted: true, align: TextAlign.center),
                ], gap: 2),
              ),
          ],
        ),
      ),
      RowX([
        const Expanded(child: Txt('Servings', muted: true)),
        SquareButton(label: 'Fewer servings', text: '−', size: 44, onTap: () => setState(() => qty = (qty - 0.5).clamp(0.5, 20))),
        SizedBox(
          width: 44,
          child: Txt(round(qty, 1), v: TV.number, align: TextAlign.center),
        ),
        SquareButton(label: 'More servings', text: '+', size: 44, onTap: () => setState(() => qty = (qty + 0.5).clamp(0.5, 20))),
      ], gap: 8),
      ErrorNote(error),
      RowX([
        Expanded(
          child: Btn(added ? 'Scan another' : 'Not right? Rescan', kind: BtnKind.secondary, onTap: rescan),
        ),
        Expanded(
          child: added ? Btn('Done', onTap: () => context.pop()) : Btn('Add to ${widget.slot.label}', onTap: add),
        ),
      ], gap: 10),
    ]);
  }
}
