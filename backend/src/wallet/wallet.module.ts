import { Module } from '@nestjs/common';
import { PaymentGatewaysService } from './payment-gateways.service';
import { WalletController } from './wallet.controller';
import { WalletService } from './wallet.service';

@Module({
  controllers: [WalletController],
  providers: [WalletService, PaymentGatewaysService],
  exports: [WalletService],
})
export class WalletModule {}
