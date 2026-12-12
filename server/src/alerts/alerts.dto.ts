import { IsBoolean, IsInt, IsNumber, IsOptional, IsString, Max, Min } from 'class-validator';

export class CreateAlertDto {
  @IsInt()
  @Min(1)
  @Max(4)
  alarmLevel!: number;

  @IsInt()
  @Min(0)
  @Max(100)
  riskScorePercent!: number;

  @IsString()
  detectedEvent!: string;

  @IsOptional()
  soundTypes?: string[];

  @IsOptional()
  @IsBoolean()
  fallDetected?: boolean;

  @IsOptional()
  @IsNumber()
  latitude?: number;

  @IsOptional()
  @IsNumber()
  longitude?: number;

  @IsOptional()
  @IsInt()
  @Min(0)
  @Max(100)
  batteryPercent?: number;

  @IsOptional()
  @IsString()
  internetStatus?: string;

  @IsOptional()
  thirtySecondSummary?: Array<Record<string, unknown>>;
}

export class HeartbeatDto {
  @IsInt()
  @Min(0)
  @Max(100)
  batteryPercent!: number;

  @IsString()
  internetStatus!: string;

  @IsOptional()
  @IsNumber()
  latitude?: number;

  @IsOptional()
  @IsNumber()
  longitude?: number;

  @IsOptional()
  @IsString()
  lastMovementUtc?: string;
}
