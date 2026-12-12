import { AlertsService, NotificationDispatcher } from '../src/alerts/alerts.service';

describe('AlertsService', () => {
  it('fans out push and MQTT only for Level 3+ alerts', async () => {
    const dispatcher: NotificationDispatcher = {
      sendPushToCaregivers: jest.fn().mockResolvedValue(undefined),
      broadcastWebSocket: jest.fn(),
      publishMqttEmergency: jest.fn().mockResolvedValue(undefined),
    };

    const service = new AlertsService(dispatcher);

    await service.createAlert('u1', {
      alarmLevel: 1,
      riskScorePercent: 58,
      detectedEvent: 'scream',
    });

    expect(dispatcher.broadcastWebSocket).toHaveBeenCalledTimes(1);
    expect(dispatcher.sendPushToCaregivers).not.toHaveBeenCalled();

    await service.createAlert('u1', {
      alarmLevel: 3,
      riskScorePercent: 94,
      detectedEvent: 'fall',
      fallDetected: true,
      batteryPercent: 38,
    });

    expect(dispatcher.sendPushToCaregivers).toHaveBeenCalledTimes(1);
    expect(dispatcher.publishMqttEmergency).toHaveBeenCalledTimes(1);
  });
});
