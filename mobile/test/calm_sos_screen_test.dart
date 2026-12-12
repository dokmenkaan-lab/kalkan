import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalkan_core/kalkan_core.dart';
import 'package:kalkan_mobile/features/monitoring/presentation/calm_sos_screen.dart';
import 'package:kalkan_mobile/features/monitoring/presentation/monitoring_view_model.dart';

void main() {
  testWidgets('SOS tap escalates to Level 3 and cancel button returns to idle',
      (tester) async {
    final vm = MonitoringViewModel();

    await tester.pumpWidget(
      MaterialApp(home: CalmSosScreen(viewModel: vm)),
    );

    expect(find.byKey(const Key('sos_button')), findsOneWidget);
    expect(find.text('REQUEST HELP'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sos_button')));
    await tester.pumpAndSettle();

    expect(vm.state.alarmLevel, AlarmLevel.level3ContactAlert);
    expect(find.byKey(const Key('cancel_ok_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('cancel_ok_button')));
    await tester.pumpAndSettle();

    expect(vm.state.alarmLevel, AlarmLevel.idle);
    expect(find.byKey(const Key('sos_button')), findsOneWidget);
  });
}
