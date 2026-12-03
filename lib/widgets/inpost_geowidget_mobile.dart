import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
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
  WebViewController? _controller;
  bool _loading = true;
  String? _error;

  bool get _isMobileWebViewSupported =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    if (!_isMobileWebViewSupported) {
      _loading = false;
      _error = 'Mapa GeoWidget jest dostępna na WWW i w aplikacji mobilnej. Użyj zakładki „Lista”.';
      return;
    }

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'CzytellaInpostChannel',
        onMessageReceived: (JavaScriptMessage message) {
          if (!mounted) return;
          try {
            final decoded = json.decode(message.message);
            if (decoded is Map) {
              final name = decoded['name']?.toString() ?? '';
              final addressLine = decoded['addressLine']?.toString() ?? '';
              final desc = decoded['locationDescription']?.toString() ?? '';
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
          } catch (_) {}
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) {
              setState(() => _loading = false);
            }
          },
          onWebResourceError: (err) {
            if (mounted && err.isForMainFrame == true) {
              setState(() {
                _loading = false;
                _error =
                    'Nie udało się załadować mapy InPost (${err.description}). Użyj zakładki „Lista”.';
              });
            }
          },
        ),
      )
      ..loadHtmlString(
        _buildGeoWidgetHtml(widget.token),
        baseUrl: 'https://czytella.pl',
      );

    _controller = controller;
  }

  static String _buildGeoWidgetHtml(String token) {
    final safeToken = token.replaceAll(RegExp(r'["<>\\]'), '');
    return '''
<!DOCTYPE html>
<html lang="pl">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no" />
  <link rel="stylesheet" href="https://geowidget.inpost.pl/inpost-geowidget.css" />
  <script src="https://geowidget.inpost.pl/inpost-geowidget.js" defer></script>
  <style>
    html, body { margin: 0; padding: 0; width: 100%; height: 100%; overflow: hidden; }
    inpost-geowidget { display: block; width: 100%; height: 100%; }
  </style>
</head>
<body>
  <inpost-geowidget
    token="$safeToken"
    language="pl"
    config="parcelCollect"
    onpoint="onPointSelected">
  </inpost-geowidget>
  <script>
    function onPointSelected(point) {
      if (!point) return;
      var payload = {
        name: point.name || '',
        addressLine: (point.address && (point.address.line1 || point.address.line2))
          ? [point.address.line1, point.address.line2].filter(Boolean).join(', ')
          : '',
        locationDescription: point.location_description || ''
      };
      if (window.CzytellaInpostChannel && window.CzytellaInpostChannel.postMessage) {
        window.CzytellaInpostChannel.postMessage(JSON.stringify(payload));
      }
    }
  </script>
</body>
</html>
''';
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.red.shade700),
          ),
        ),
      );
    }
    if (_controller == null) {
      return const SizedBox.shrink();
    }
    return Stack(
      children: [
        WebViewWidget(controller: _controller!),
        if (_loading)
          const Center(child: CircularProgressIndicator()),
      ],
    );
  }
}
