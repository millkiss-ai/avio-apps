import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { AdminGuard } from '../admin/admin.guard';
import { EconomyController } from './economy.controller';
import { EconomyService } from './economy.service';

@Module({
  imports: [JwtModule.register({})],
  controllers: [EconomyController],
  providers: [EconomyService, AdminGuard],
  exports: [EconomyService],
})
export class EconomyModule {}
