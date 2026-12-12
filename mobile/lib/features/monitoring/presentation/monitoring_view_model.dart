import 'package:flutter/foundation.dart';
import 'package:kalkan_core/kalkan_core.dart';

@immutable
class MonitoringUiState {
  const MonitoringUiState({
    required this.alarmLevel,
    required this.riskScorePercent,
    required this.isListeningActive,
    required this.isOfflineMode,
    required this.primaryReasonLabel,
    this.soundLevel = 0.0,
    this.lastHeardText = '',
    this.statusMessage = 'You are safe. Kalkan is quietly watching.',
  });

  final AlarmLevel alarmLevel;
  final int riskScorePercent;
  final bool isListeningActive;
  final bool isOfflineMode;
  final String primaryReasonLabel;
  final double soundLevel;
  final String lastHeardText;
  final String statusMessage;

  MonitoringUiState copyWith({
    AlarmLevel? alarmLevel,
    int? riskScorePercent,
    bool? isListeningActive,
    bool? isOfflineMode,
    String? primaryReasonLabel,
    double? soundLevel,
    String? lastHeardText,
    String? statusMessage,
  }) {
    return MonitoringUiState(
      alarmLevel: alarmLevel ?? this.alarmLevel,
      riskScorePercent: riskScorePercent ?? this.riskScorePercent,
      isListeningActive: isListeningActive ?? this.isListeningActive,
      isOfflineMode: isOfflineMode ?? this.isOfflineMode,
      primaryReasonLabel: primaryReasonLabel ?? this.primaryReasonLabel,
      soundLevel: soundLevel ?? this.soundLevel,
      lastHeardText: lastHeardText ?? this.lastHeardText,
      statusMessage: statusMessage ?? this.statusMessage,
    );
  }
}

/// MVVM ViewModel mediating between on-device detectors, [RiskFusionEngine],
/// [AlarmStateMachine] and the neurodivergent-friendly UI.
class MonitoringViewModel extends ChangeNotifier {
  MonitoringViewModel({
    RiskFusionEngine? fusionEngine,
    AlarmStateMachine? stateMachine,
    this.profile = const RiskProfile(),
    this.onDispatchAlert,
  })  : _fusion = fusionEngine ?? RiskFusionEngine(),
        _sm = stateMachine ?? AlarmStateMachine();

  final RiskFusionEngine _fusion;
  final AlarmStateMachine _sm;
  final RiskProfile profile;
  final Future<void> Function(AlarmAction action, RiskAssessment assessment)?
      onDispatchAlert;

  MonitoringUiState _state = const MonitoringUiState(
    alarmLevel: AlarmLevel.idle,
    riskScorePercent: 0,
    isListeningActive: true,
    isOfflineMode: false,
    primaryReasonLabel: 'normal',
  );

  MonitoringUiState get state => _state;

  Future<void> ingestObservation(Observation obs, {DateTime? now}) async {
    final ts = now ?? obs.timestamp;
    _fusion.addObservation(obs);
    await evaluateTick(ts);
  }

  Future<void> evaluateTick(DateTime now) async {
    final assessment = _fusion.evaluate(now, profile: profile);
    final transition = _sm.tick(assessment, now);

    for (final action in transition.actions) {
      await onDispatchAlert?.call(action, assessment);
    }

    _state = _state.copyWith(
      alarmLevel: transition.currentLevel,
      riskScorePercent: assessment.scorePercent,
      primaryReasonLabel: assessment.primaryReason?.name ?? 'normal',
      statusMessage: _messageForLevel(transition.currentLevel),
    );
    notifyListeners();
  }

  Future<void> triggerManualSos(DateTime now) async {
    await ingestObservation(
      Observation(
        type: SignalType.manualSos,
        confidence: 1.0,
        timestamp: now,
      ),
      now: now,
    );
  }

  void updateListeningStatus({required bool active}) {
    _state = _state.copyWith(isListeningActive: active);
    notifyListeners();
  }

  void updateSoundLevel(double level) {
    _state = _state.copyWith(soundLevel: level.clamp(0.0, 1.0));
    notifyListeners();
  }

  void updateLiveTranscript(String text) {
    _state = _state.copyWith(lastHeardText: text);
    notifyListeners();
  }

  void cancelByUser(DateTime now) {
    _sm.cancelByUser(now);
    _fusion.clear();
    _state = _state.copyWith(
      alarmLevel: AlarmLevel.idle,
      riskScorePercent: 0,
      primaryReasonLabel: 'normal',
      statusMessage: 'Cancelled. You are safe.',
    );
    notifyListeners();
  }

  String _messageForLevel(AlarmLevel level) {
    switch (level) {
      case AlarmLevel.idle:
        return 'You are safe. Kalkan is quietly watching.';
      case AlarmLevel.level1CheckIn:
        return 'Are you in trouble? Tap the green button if you are okay.';
      case AlarmLevel.level2GentleAlert:
        return 'Cancel if you are okay. Your contacts will be notified soon.';
      case AlarmLevel.level3ContactAlert:
        return 'Sending your location and status to trusted contacts.';
      case AlarmLevel.level4Emergency:
        return 'Emergency active. 112 guidance and live location shared.';
    }
  }
}
