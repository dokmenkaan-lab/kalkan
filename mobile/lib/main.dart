import 'package:flutter/material.dart';
import 'features/ai_pipeline/active_listening_service.dart';
import 'features/monitoring/presentation/calm_sos_screen.dart';
import 'features/monitoring/presentation/monitoring_view_model.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final viewModel = MonitoringViewModel();
  final listener = ActiveListeningService(viewModel: viewModel);
  listener.start();
  runApp(KalkanApp(viewModel: viewModel));
}

class KalkanApp extends StatelessWidget {
  const KalkanApp({super.key, required this.viewModel});

  final MonitoringViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kalkan',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: CalmSosScreen(viewModel: viewModel),
    );
  }
}
