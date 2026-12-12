import { Module } from '@nestjs/common';
import { AlertsController } from './alerts/alerts.controller';
import { AlertsGateway } from './alerts/alerts.gateway';
import { AlertsService, NotificationDispatcher } from './alerts/alerts.service';
import { CaregiverController } from './caregiver/caregiver.controller';

@Module({
  controllers: [AlertsController, CaregiverController],
  providers: [
    AlertsGateway,
    {
      provide: AlertsService,
      inject: [AlertsGateway],
      useFactory: (gateway: AlertsGateway) => {
        const dispatcher: NotificationDispatcher = {
          sendPushToCaregivers: async (_userId, _alert) => {
            // Production: Firebase Admin SDK + Twilio/Netgsm SMS fallback
          },
          broadcastWebSocket: (userId, alert) => gateway.emitAlert(userId, alert),
          publishMqttEmergency: async (_userId, _alert) => {
            // Production: publish to kalkan/emergency/{userId} for smart home lights/door
          },
        };
        return new AlertsService(dispatcher);
      },
    },
  ],
})
export class AppModule {}
