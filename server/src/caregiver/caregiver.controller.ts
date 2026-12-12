import { Body, Controller, Get, Param, Post } from '@nestjs/common';
import { HeartbeatDto } from '../alerts/alerts.dto';
import { AlertsGateway } from '../alerts/alerts.gateway';
import { AlertsService } from '../alerts/alerts.service';

@Controller('caregiver/protected/:protectedUserId')
export class CaregiverController {
  private readonly latestHeartbeats = new Map<string, HeartbeatDto & { lastSeenUtc: string }>();

  constructor(
    private readonly alertsService: AlertsService,
    private readonly gateway: AlertsGateway,
  ) {}

  @Post('heartbeat')
  recordHeartbeat(
    @Param('protectedUserId') protectedUserId: string,
    @Body() dto: HeartbeatDto,
  ) {
    const snap = { ...dto, lastSeenUtc: new Date().toISOString() };
    this.latestHeartbeats.set(protectedUserId, snap);
    this.gateway.emitTelemetry(protectedUserId, snap);
    return snap;
  }

  @Get('dashboard')
  getDashboard(@Param('protectedUserId') protectedUserId: string) {
    return {
      protectedUserId,
      liveStatus: this.latestHeartbeats.get(protectedUserId) ?? null,
      recentAlerts: this.alertsService.getHistory(protectedUserId),
    };
  }
}
