import { Module } from '@nestjs/common';
import { RealtimeModule } from '../realtime/realtime.module';
import { GiftsController } from './gifts.controller';
import { GiftsService } from './gifts.service';

@Module({
  imports: [RealtimeModule],
  controllers: [GiftsController],
  providers: [GiftsService],
})
export class GiftsModule {}
