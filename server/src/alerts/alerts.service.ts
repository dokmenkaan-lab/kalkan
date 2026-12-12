import { Injectable, Logger } from '@nestjs/common';
import { CreateAlertDto } from './alerts.dto';

export interface AlertRecord extends CreateAlertDto {
  id: string;
  protectedUserId: string;
  createdAtUtc: string;
  resolutionStatus: 'active' | 'acknowledged' | 'cancelled';
}

export interface NotificationDispatcher {
  sendPushToCaregivers(protectedUserId: string, alert: AlertRecord): Promise<void>;
  broadcastWebSocket(protectedUserId: string, alert: AlertRecord): void;
  publishMqttEmergency(protectedUserId: string, alert: AlertRecord): Promise<void>;
}

@Injectable()
export class AlertsService {
  private readonly logger = new Logger(AlertsService.name);
  private readonly recentAlerts = new Map<string, AlertRecord[]>();

  constructor(private readonly dispatcher: NotificationDispatcher) {}

  async createAlert(protectedUserId: string, dto: CreateAlertDto): Promise<AlertRecord> {
    const record: AlertRecord = {
      ...dto,
      id: `alt_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`,
      protectedUserId,
      createdAtUtc: new Date().toISOString(),
      resolutionStatus: 'active',
    };

    const list = this.recentAlerts.get(protectedUserId) ?? [];
    list.unshift(record);
    this.recentAlerts.set(protectedUserId, list.slice(0, 100));

    // Real-time fan-out: WebSocket + FCM push + MQTT (for home automation lights/unlock)
    this.dispatcher.broadcastWebSocket(protectedUserId, record);

    if (dto.alarmLevel >= 3) {
      await Promise.allSettled([
        this.dispatcher.sendPushToCaregivers(protectedUserId, record),
        this.dispatcher.publishMqttEmergency(protectedUserId, record),
      ]);
      this.logger.warn(
        `CRITICAL ALERT L${dto.alarmLevel} for user=${protectedUserId} event=${dto.detectedEvent} risk=${dto.riskScorePercent}%`,
      );
    }

    return record;
  }

  getHistory(protectedUserId: string): AlertRecord[] {
    return this.recentAlerts.get(protectedUserId) ?? [];
  }

  acknowledgeAlert(protectedUserId: string, alertId: string): AlertRecord | null {
    const list = this.recentAlerts.get(protectedUserId) ?? [];
    const target = list.find((a) => a.id === alertId);
    if (!target) return null;
    target.resolutionStatus = 'acknowledged';
    this.dispatcher.broadcastWebSocket(protectedUserId, target);
    return target;
  }
}
