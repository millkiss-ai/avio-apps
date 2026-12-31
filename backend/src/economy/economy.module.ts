import { Module } from '@nestjs/common';
import { AdminGuard } from '../auth/admin.guard';
import { RealtimeModule } from '../realtime/realtime.module';
import { AdminController } from './admin.controller';
import { EconomyController } from './economy.controller';
import { EconomyService } from './economy.service';

@Module({
  imports: [RealtimeModule],
  controllers: [EconomyController, AdminController],
  providers: [EconomyService, AdminGuard],
  exports: [EconomyService],
})
export class EconomyModule {}
