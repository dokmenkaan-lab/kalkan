import 'package:flutter/material.dart';
import 'package:kalkan_core/kalkan_core.dart';
import 'monitoring_view_model.dart';

/// Neurodivergent-friendly, sensory-safe main screen:
/// - High contrast, calm dark-slate & soft sage/amber palette (no harsh red strobing)
/// - Large picture-supported single-tap buttons
/// - Clear, literal Turkish labels
class CalmSosScreen extends StatelessWidget {
  const CalmSosScreen({super.key, required this.viewModel});

  final MonitoringViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final state = viewModel.state;
        final isAlertActive = state.alarmLevel != AlarmLevel.idle;

        return Scaffold(
          backgroundColor: const Color(0xFF0F172A),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _StatusBanner(
                    level: state.alarmLevel,
                    message: state.statusMessage,
                  ),
                  const SizedBox(height: 12),
                  _LiveSensorStrip(state: state),
                  const SizedBox(height: 20),
                  Expanded(
                    child: isAlertActive
                        ? _CalmCancelButton(
                            onPressed: () =>
                                viewModel.cancelByUser(DateTime.now()),
                          )
                        : _SingleTapSosButton(
                            onPressed: () =>
                                viewModel.triggerManualSos(DateTime.now()),
                          ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: _PictureActionTile(
                          icon: Icons.medical_information_rounded,
                          label: 'Emergency Card',
                          color: const Color(0xFF1E3A5F),
                          onTap: () {},
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _PictureActionTile(
                          icon: Icons.family_restroom_rounded,
                          label: 'Call Family',
                          color: const Color(0xFF1E4D3B),
                          onTap: () {},
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LiveSensorStrip extends StatelessWidget {
  const _LiveSensorStrip({required this.state});

  final MonitoringUiState state;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                state.isListeningActive ? Icons.mic : Icons.mic_off,
                color: state.isListeningActive
                    ? const Color(0xFF34D399)
                    : Colors.white38,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                state.isListeningActive ? 'Listening' : 'Mic Off',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: state.soundLevel,
                    minHeight: 6,
                    backgroundColor: Colors.white12,
                    valueColor: const AlwaysStoppedAnimation(Color(0xFF34D399)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'Risk ${state.riskScorePercent}%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (state.lastHeardText.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Heard: "${state.lastHeardText}"',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.level, required this.message});

  final AlarmLevel level;
  final String message;

  @override
  Widget build(BuildContext context) {
    final bg = level == AlarmLevel.idle
        ? const Color(0xFF1E293B)
        : const Color(0xFF78350F);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white24, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(
            level == AlarmLevel.idle
                ? Icons.shield_rounded
                : Icons.notifications_paused_rounded,
            color: const Color(0xFFA7F3D0),
            size: 36,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SingleTapSosButton extends StatelessWidget {
  const _SingleTapSosButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      key: const Key('sos_button'),
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFFD97706), // Warm amber (calmer than harsh neon red)
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.front_hand_rounded, size: 72),
          SizedBox(height: 16),
          Text(
            'REQUEST HELP',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
          ),
          SizedBox(height: 8),
          Text(
            'Tap to notify your trusted contacts',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

class _CalmCancelButton extends StatelessWidget {
  const _CalmCancelButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      key: const Key('cancel_ok_button'),
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF059669),
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.check_circle_outline_rounded, size: 80),
          SizedBox(height: 16),
          Text(
            'I AM OKAY / CANCEL',
            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _PictureActionTile extends StatelessWidget {
  const _PictureActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: 112,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 36),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
