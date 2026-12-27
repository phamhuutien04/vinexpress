import 'package:flutter/material.dart';
import 'google_maps_launcher_icon.dart';

/// Map-first delivery layout, with the same header and floating bottom panel
/// as the ordinary delivery navigation screen.
class DeliveryMapScaffold extends StatelessWidget {
  const DeliveryMapScaffold({
    super.key,
    required this.code,
    required this.map,
    required this.panel,
    required this.onExternalMap,
    required this.onRecenter,
  });
  final String code;
  final Widget map, panel;
  final VoidCallback onExternalMap, onRecenter;

  @override
  Widget build(BuildContext context) {
    const jade = Color(0xFF00796B);
    const deep = Color(0xFF005B4F);
    Widget controls() => Column(mainAxisSize: MainAxisSize.min, children: [
      Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        elevation: 3,
        child: IconButton(tooltip: 'Google Maps', onPressed: onExternalMap,
          icon: const GoogleMapsLauncherIcon(size: 25)),
      ),
      const SizedBox(height: 10),
      Material(
        color: jade,
        borderRadius: BorderRadius.circular(14),
        elevation: 3,
        child: IconButton(tooltip: 'Về vị trí hiện tại', onPressed: onRecenter,
          icon: const Icon(Icons.my_location_rounded, color: Colors.white)),
      ),
    ]);
    Widget mapView() => Stack(fit: StackFit.expand, children: [
      map,
      Positioned(top: 16, right: 14, child: controls()),
    ]);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 62,
        titleSpacing: 14,
        automaticallyImplyLeading: false,
        foregroundColor: Colors.white,
        backgroundColor: jade,
        flexibleSpace: Container(decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [deep, jade, deep]),
        )),
        title: Row(children: [
          Material(
            color: deep,
            shape: CircleBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.25))),
            child: IconButton(tooltip: 'Quay lại', onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 19)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(code, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 15))),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: deep, borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: 0.25))),
            child: const Text('● Đang giao hoàn', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
          ),
        ]),
      ),
      body: LayoutBuilder(builder: (context, constraints) {
        if (constraints.maxWidth >= 820) {
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: mapView()),
            SizedBox(width: 380, child: panel),
          ]);
        }
        return Stack(fit: StackFit.expand, children: [
          mapView(),
          Positioned(left: 0, right: 0, bottom: 0, child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 680, maxHeight: constraints.maxHeight * 0.56),
              child: panel,
            ),
          )),
        ]);
      }),
    );
  }
}
