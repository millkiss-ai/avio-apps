import { Module } from '@nestjs/common';
import { RealtimeModule } from '../realtime/realtime.module';
import { LiveController } from './live.controller';
import { LiveService } from './live.service';

@Module({
  imports: [RealtimeModule],
  controllers: [LiveController],
  providers: [LiveService],
  exports: [LiveService],
})
export class LiveModule {}
