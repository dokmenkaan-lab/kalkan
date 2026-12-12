import {
  OnGatewayConnection,
  SubscribeMessage,
  WebSocketGateway,
  WebSocketServer,
} from '@nestjs/websockets';
import { Server, Socket } from 'socket.io';
import { AlertRecord } from './alerts.service';

@WebSocketGateway({ namespace: '/realtime', cors: { origin: '*' } })
export class AlertsGateway implements OnGatewayConnection {
  @WebSocketServer()
  server!: Server;

  handleConnection(client: Socket) {
    const protectedUserId = client.handshake.query.protectedUserId;
    if (typeof protectedUserId === 'string' && protectedUserId.length > 0) {
      client.join(`user:${protectedUserId}`);
    }
  }

  @SubscribeMessage('subscribe_user')
  handleSubscribe(client: Socket, payload: { protectedUserId: string }) {
    if (payload?.protectedUserId) {
      client.join(`user:${payload.protectedUserId}`);
    }
  }

  emitAlert(protectedUserId: string, alert: AlertRecord) {
    this.server?.to(`user:${protectedUserId}`).emit('alert_event', alert);
  }

  emitTelemetry(protectedUserId: string, telemetry: Record<string, unknown>) {
    this.server?.to(`user:${protectedUserId}`).emit('telemetry_update', telemetry);
  }
}
