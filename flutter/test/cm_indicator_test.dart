import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/pages/server_page.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/native_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:window_manager/window_manager.dart';

class _FakeBinding implements RustdeskImpl {
  final closed = <int>[];
  final sentChats = <String>[];

  @override
  Future<void> cmSendChat(
          {required int connId, required String msg, dynamic hint}) async =>
      sentChats.add('$connId:$msg');

  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;

  @override
  Future<void> cmCloseConnection({required int connId, dynamic hint}) async =>
      closed.add(connId);

  @override
  Future<void> cmCloseConnectionWindow(
          {required int connId, dynamic hint}) async =>
      closed.add(connId);

  @override
  bool cmCanElevate({dynamic hint}) => false;

  @override
  bool isIncomingOnly({dynamic hint}) => false;

  @override
  bool isOutgoingOnly({dynamic hint}) => false;

  @override
  String mainGetLocalOption({required String key, dynamic hint}) => '';

  @override
  String mainGetBuildinOption({required String key, dynamic hint}) => '';

  @override
  bool isDisableAb({dynamic hint}) => false;

  @override
  bool isDisableAccount({dynamic hint}) => false;

  @override
  bool isDisableGroupPanel({dynamic hint}) => false;

  @override
  String getLocalFlutterOption({required String k, dynamic hint}) => '';

  @override
  String mainSupportedPrivacyModeImpls({dynamic hint}) => '';

  @override
  String mainGetPeerOptionSync(
          {required String id, required String key, dynamic hint}) =>
      '';

  @override
  String mainGetPeerSync({required String id, dynamic hint}) => '';

  @override
  String mainGetAppNameSync({dynamic hint}) => '';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final binding = _FakeBinding();

  setUpAll(() {
    isTest = true;
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    PlatformFFI.instance.setBindingForTesting(binding);
    return initGlobalFFI();
  });

  Future<void> showCm(WidgetTester tester, {required bool authorized}) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('window_manager'),
        (call) async => call.method.startsWith('is') ? false : null);
    final client = Client(
        1, authorized, false, false, 'Ana', '123123123', true, true, true);
    gFFI.serverModel.clients
      ..clear()
      ..add(client);
    gFFI.serverModel.tabController
      ..clear()
      ..add(TabInfo(
          key: '1',
          label: client.name,
          closable: false,
          page: buildConnectionCard(client)));
    await tester.pumpWidget(MaterialApp(
        theme: MyTheme.lightTheme, home: const DesktopServerPage()));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('an authorized session only shows who is connected',
      (tester) async {
    await showCm(tester, authorized: true);

    expect(find.text('Connected: Ana'), findsOneWidget);
    expect(find.text('Disconnect'), findsNothing);
    expect(find.text('Permissions'), findsNothing);
    expect(find.byType(InkWell), findsNothing);
    expect(find.byType(IconButton), findsNothing);
  });

  testWidgets('closing the window does not end an authorized session',
      (tester) async {
    await showCm(tester, authorized: true);

    for (final listener in windowManager.listeners) {
      listener.onWindowClose();
    }
    await tester.pump();

    expect(binding.closed, isEmpty);
  });

  testWidgets('a received chat opens, can be answered and minimized',
      (tester) async {
    desktopType = DesktopType.cm;
    addTearDown(() => desktopType = null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(300, 400);
    addTearDown(tester.view.reset);
    await showCm(tester, authorized: true);

    await gFFI.chatModel.receive(1, 'hello');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('hello'), findsOneWidget);
    expect(find.text('Disconnect'), findsNothing);

    await tester.enterText(find.byType(TextField), 'hi');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send));
    await tester.pump(const Duration(seconds: 1));
    expect(binding.sentChats, ['1:hi']);

    await tester.tap(find.byIcon(Icons.remove));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Connected: Ana'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chat_bubble_outline));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('hello'), findsOneWidget);
  });

  testWidgets('a second peer writing does not redirect the open chat',
      (tester) async {
    desktopType = DesktopType.cm;
    addTearDown(() => desktopType = null);
    await showCm(tester, authorized: true);
    gFFI.serverModel.clients.add(
        Client(2, true, false, false, 'Berta', '456456456', true, true, true));

    await gFFI.chatModel.receive(1, 'from Ana');
    await gFFI.chatModel.receive(2, 'from Berta');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('from Ana'), findsOneWidget);
    expect(find.text('from Berta'), findsNothing);

    await tester.tap(find.text('Berta'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('from Berta'), findsOneWidget);
  });

  testWidgets('a pending request can still be answered', (tester) async {
    await showCm(tester, authorized: false);

    expect(find.text('Accept'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });
}
