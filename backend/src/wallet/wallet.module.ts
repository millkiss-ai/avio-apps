import { Module } from '@nestjs/common';
import { EconomyModule } from '../economy/economy.module';
import { PaymentGatewaysService } from './payment-gateways.service';
import { WalletController } from './wallet.controller';
import { WalletService } from './wallet.service';

@Module({
  imports: [EconomyModule],
  controllers: [WalletController],
  providers: [WalletService, PaymentGatewaysService],
  exports: [WalletService, PaymentGatewaysService],
})
export class WalletModule {}
