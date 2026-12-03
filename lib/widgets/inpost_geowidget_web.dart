import 'dart:js_interop';
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;
import 'inpost_geowidget_types.dart';

class InpostGeoWidgetView extends StatefulWidget {
  final String token;
  final ValueChanged<InpostSelectedPoint> onPointSelected;

  const InpostGeoWidgetView({
    super.key,
    required this.token,
    required this.onPointSelected,
  });

  @override
  State<InpostGeoWidgetView> createState() => _InpostGeoWidgetViewState();
}

class _InpostGeoWidgetViewState extends State<InpostGeoWidgetView> {
  static int _viewCounter = 0;
  late final String _viewType;

  @override
  void initState() {
    super.initState();
    _viewCounter += 1;
    _viewType = 'czytella-inpost-geowidget-$_viewCounter';

    final token = widget.token;
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final container = web.document.createElement('div') as web.HTMLDivElement
        ..style.width = '100%'
        ..style.height = '100%';

      final widgetEl = web.document.createElement('inpost-geowidget');
      widgetEl.setAttribute('token', token);
      widgetEl.setAttribute('language', 'pl');
      widgetEl.setAttribute('config', 'parcelCollect');
      widgetEl.setAttribute('style', 'display:block;width:100%;height:100%;');

      widgetEl.addEventListener(
        'onpoint',
        ((web.Event event) {
          if (!mounted) return;
          final custom = event as web.CustomEvent;
          final detail = custom.detail?.dartify();
          if (detail is Map) {
            final name = detail['name']?.toString() ?? '';
            final addr = detail['address'];
            String addressLine = '';
            if (addr is Map) {
              final l1 = addr['line1']?.toString() ?? '';
              final l2 = addr['line2']?.toString() ?? '';
              addressLine = [l1, l2].where((s) => s.isNotEmpty).join(', ');
            }
            final desc = detail['location_description']?.toString() ?? '';
            if (name.isNotEmpty) {
              widget.onPointSelected(
                InpostSelectedPoint(
                  name: name,
                  addressLine: addressLine,
                  locationDescription: desc,
                ),
              );
            }
          }
        }).toJS,
      );

      container.appendChild(widgetEl);
      return container;
    });
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
