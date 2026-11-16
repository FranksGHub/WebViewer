import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(
    const [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown],
  );
  runApp(const DeviceViewerApp());
}

Uri? normalizeAddress(String value) {
  final input = value.trim();
  if (input.isEmpty) return null;

  final hasScheme = RegExp(r'^[a-z][a-z0-9+.-]*://', caseSensitive: false)
      .hasMatch(input);
  final address = hasScheme
      ? input
      : 'http://$input';
  final uri = Uri.tryParse(address);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    return null;
  }
  return uri;
}

class DeviceViewerApp extends StatelessWidget {
  const DeviceViewerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WebViewer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF167DCC),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF4F7FA),
      ),
      home: const DeviceViewerPage(),
    );
  }
}

class Favorite {
  const Favorite({required this.label, required this.url});

  final String label;
  final String url;
}

class DeviceViewerPage extends StatefulWidget {
  const DeviceViewerPage({super.key});

  @override
  State<DeviceViewerPage> createState() => _DeviceViewerPageState();
}

class _DeviceViewerPageState extends State<DeviceViewerPage> {
  static const _favoriteCount = 5;
  static const _addressKey = 'current_address';

  final _addressController = TextEditingController();
  WebViewController? _webViewController;
  List<Favorite> _favorites = List.generate(
    _favoriteCount,
    (index) => Favorite(label: '${index + 1}', url: ''),
  );
  bool _isLoading = false;
  String? _pageError;

  @override
  void initState() {
    super.initState();
    _restorePreferences();
  }

  WebViewController _ensureWebViewController() {
    return _webViewController ??= WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: _onPageStarted,
          onPageFinished: (_) {
            if (mounted) setState(() => _isLoading = false);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? true) {
              if (mounted) {
                setState(() {
                  _isLoading = false;
                  _pageError = error.description;
                });
              }
            }
          },
        ),
      );
  }

  @override
  void dispose() {
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _restorePreferences() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final savedFavorites = List.generate(
        _favoriteCount,
        (index) => Favorite(
          label: preferences.getString('favorite_${index}_label') ?? '${index + 1}',
          url: preferences.getString('favorite_${index}_url') ?? '',
        ),
      );
      final savedAddress = preferences.getString(_addressKey) ?? '';
      if (!mounted) return;
      setState(() => _favorites = savedFavorites);
      if (savedAddress.isNotEmpty) {
        await _loadAddress(savedAddress, persist: false);
      }
    } catch (error) {
      _showMessage('Could not restore saved settings: $error');
    }
  }

  void _onPageStarted(String address) {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _pageError = null;
    });
    _addressController.value = TextEditingValue(
      text: address,
      selection: TextSelection.collapsed(offset: address.length),
    );
    _saveCurrentAddress(address);
  }

  Future<void> _loadAddress(String value, {bool persist = true}) async {
    final uri = normalizeAddress(value);
    if (uri == null) {
      _showMessage('Enter a valid http:// or https:// address.');
      return;
    }

    final address = uri.toString();
    final controller = _ensureWebViewController();
    setState(() {
      _pageError = null;
      _isLoading = true;
      _addressController.text = address;
    });
    if (persist) await _saveCurrentAddress(address);
    try {
      await controller.loadRequest(uri);
    } catch (error) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _pageError = error.toString();
        });
      }
      _showMessage('Could not open page: $error');
    }
  }

  Future<void> _saveCurrentAddress(String address) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_addressKey, address);
    } catch (error) {
      _showMessage('Could not save the current address: $error');
    }
  }

  Future<void> _saveFavorite(int index, Favorite favorite) async {
    setState(() => _favorites[index] = favorite);
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString('favorite_${index}_label', favorite.label);
      await preferences.setString('favorite_${index}_url', favorite.url);
    } catch (error) {
      _showMessage('Could not save favorite: $error');
    }
  }

  Future<void> _editFavorite(int index) async {
    final favorite = _favorites[index];
    final result = await showDialog<Favorite>(
      context: context,
      builder: (context) => _FavoriteDialog(favorite: favorite),
    );
    if (result != null) await _saveFavorite(index, result);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              child: Row(
                children: List.generate(_favoriteCount, (index) {
                  final favorite = _favorites[index];
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: index == _favoriteCount - 1 ? 0 : 8,
                      ),
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: favorite.url.isEmpty
                              ? () => _editFavorite(index)
                              : () => _loadAddress(favorite.url),
                          onLongPress: () => _editFavorite(index),
                          child: Container(
                            height: 48,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: const Color(0xFFDCE4EB),
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              favorite.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                color: Color(0xFF263746),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Container(
                height: 50,
                padding: const EdgeInsets.only(left: 14, right: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: const Color(0xFFDCE4EB)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.language,
                      size: 20,
                      color: Color(0xFF718394),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('addressField'),
                        controller: _addressController,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.go,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(
                          hintText: 'Enter device address',
                          border: InputBorder.none,
                          isDense: true,
                        ),
                        onSubmitted: _loadAddress,
                      ),
                    ),
                    IconButton(
                      tooltip: _addressController.text.isEmpty
                          ? 'Open address'
                          : 'Reload page',
                      onPressed: () => _loadAddress(_addressController.text),
                      icon: const Icon(Icons.arrow_forward_rounded),
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ],
                ),
              ),
            ),
            if (_isLoading) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: _addressController.text.isEmpty
                  ? const _EmptyPage()
                  : Stack(
                      children: [
                        WebViewWidget(controller: _webViewController!),
                        if (_pageError != null)
                          Positioned.fill(
                            child: ColoredBox(
                              color: const Color(0xFFF4F7FA),
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.wifi_off_rounded,
                                        size: 42,
                                        color: Color(0xFF718394),
                                      ),
                                      const SizedBox(height: 12),
                                      const Text(
                                        'Page could not be loaded',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 17,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        _pageError!,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Color(0xFF718394),
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      FilledButton.icon(
                                        onPressed: () => _loadAddress(
                                          _addressController.text,
                                        ),
                                        icon: const Icon(Icons.refresh),
                                        label: const Text('Try again'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyPage extends StatelessWidget {
  const _EmptyPage();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.devices_rounded, size: 48, color: Color(0xFF8A9AA8)),
            SizedBox(height: 12),
            Text(
              'Connect to a device',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Color(0xFF263746),
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Enter its local network address above, or long-press a favorite to set it up.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF718394)),
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoriteDialog extends StatefulWidget {
  const _FavoriteDialog({required this.favorite});

  final Favorite favorite;

  @override
  State<_FavoriteDialog> createState() => _FavoriteDialogState();
}

class _FavoriteDialogState extends State<_FavoriteDialog> {
  late final TextEditingController _labelController;
  late final TextEditingController _urlController;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _labelController = TextEditingController(text: widget.favorite.label);
    _urlController = TextEditingController(text: widget.favorite.url);
  }

  @override
  void dispose() {
    _labelController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final uri = normalizeAddress(_urlController.text)!;
    Navigator.of(context).pop(
      Favorite(label: _labelController.text.trim(), url: uri.toString()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit favorite'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _labelController,
              autofocus: true,
              maxLength: 5,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Button text',
                hintText: 'Max. 5 characters',
                counterText: '',
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter button text.'
                  : null,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _urlController,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Device URL',
                hintText: '192.168.1.50',
              ),
              validator: (value) => normalizeAddress(value ?? '') == null
                  ? 'Enter a valid device URL.'
                  : null,
              onFieldSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
