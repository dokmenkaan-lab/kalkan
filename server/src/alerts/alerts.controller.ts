import { Body, Controller, Get, Headers, Param, Patch, Post } from '@nestjs/common';
import { CreateAlertDto } from './alerts.dto';
import { AlertsService } from './alerts.service';

@Controller('alerts')
export class AlertsController {
  constructor(private readonly alertsService: AlertsService) {}

  @Post()
  create(
    @Headers('x-user-id') userId: string,
    @Body() dto: CreateAlertDto,
  ) {
    return this.alertsService.createAlert(userId || 'demo-user', dto);
  }

  @Get(':protectedUserId')
  history(@Param('protectedUserId') protectedUserId: string) {
    return this.alertsService.getHistory(protectedUserId);
  }

  @Patch(':protectedUserId/:alertId/ack')
  acknowledge(
    @Param('protectedUserId') protectedUserId: string,
    @Param('alertId') alertId: string,
  ) {
    return this.alertsService.acknowledgeAlert(protectedUserId, alertId);
  }
}
