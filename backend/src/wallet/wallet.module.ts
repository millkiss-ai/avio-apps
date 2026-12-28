import { Module } from '@nestjs/common';
import { PaymentGatewaysService } from './payment-gateways.service';
import { WalletController } from './wallet.controller';
import { WalletService } from './wallet.service';

@Module({
  controllers: [WalletController],
  providers: [WalletService, PaymentGatewaysService],
  exports: [WalletService, PaymentGatewaysService],
})
export class WalletModule {}
