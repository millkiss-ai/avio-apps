import { Module } from '@nestjs/common';
import { EconomyModule } from '../economy/economy.module';
import { RealtimeModule } from '../realtime/realtime.module';
import { GiftsController } from './gifts.controller';
import { GiftsService } from './gifts.service';

@Module({
  imports: [RealtimeModule, EconomyModule],
  controllers: [GiftsController],
  providers: [GiftsService],
})
export class GiftsModule {}
