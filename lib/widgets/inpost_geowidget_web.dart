import 'dart:js_interop';
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;
import 'inpost_geowidget_types.dart';

@JS('__czytellaOnInpostPoint')
external set _onInpostPointCallback(JSFunction? fn);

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

  void _handlePointPayload(Object? raw) {
    if (!mounted || raw is! Map) return;
    final name = raw['name']?.toString() ?? '';
    if (name.isEmpty) return;

    String addressLine = '';
    final addr = raw['address'];
    if (addr is Map) {
      final l1 = addr['line1']?.toString() ?? '';
      final l2 = addr['line2']?.toString() ?? '';
      addressLine = [l1, l2].where((s) => s.isNotEmpty).join(', ');
    }
    if (addressLine.isEmpty) {
      final details = raw['address_details'];
      if (details is Map) {
        final street = details['street']?.toString() ?? '';
        final building = details['building_number']?.toString() ?? '';
        final postCode = details['post_code']?.toString() ?? '';
        final city = details['city']?.toString() ?? '';
        final line1 = [street, building].where((s) => s.isNotEmpty).join(' ');
        final line2 = [postCode, city].where((s) => s.isNotEmpty).join(' ');
        addressLine = [line1, line2].where((s) => s.isNotEmpty).join(', ');
      }
    }

    final desc = raw['location_description']?.toString() ?? '';
    widget.onPointSelected(
      InpostSelectedPoint(
        name: name,
        addressLine: addressLine,
        locationDescription: desc,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _viewCounter += 1;
    _viewType = 'czytella-inpost-geowidget-$_viewCounter';

    _onInpostPointCallback = ((JSAny? pointJs) {
      _handlePointPayload(pointJs?.dartify());
    }).toJS;

    final token = widget.token;
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final container = web.document.createElement('div') as web.HTMLDivElement
        ..style.width = '100%'
        ..style.height = '100%';

      final widgetEl = web.document.createElement('inpost-geowidget');
      widgetEl.setAttribute('token', token);
      widgetEl.setAttribute('language', 'pl');
      widgetEl.setAttribute('config', 'parcelCollect');
      widgetEl.setAttribute('onpoint', '__czytellaOnInpostPoint');
      widgetEl.setAttribute('style', 'display:block;width:100%;height:100%;');

      container.appendChild(widgetEl);
      return container;
    });
  }

  @override
  void dispose() {
    _onInpostPointCallback = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
