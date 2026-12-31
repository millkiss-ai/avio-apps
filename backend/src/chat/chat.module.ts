import { Module } from '@nestjs/common';
import { EconomyModule } from '../economy/economy.module';
import { RealtimeModule } from '../realtime/realtime.module';
import { ChatController } from './chat.controller';
import { ChatService } from './chat.service';
import { TranslationService } from './translation.service';

@Module({
  imports: [RealtimeModule, EconomyModule],
  controllers: [ChatController],
  providers: [ChatService, TranslationService],
  exports: [ChatService, TranslationService],
})
export class ChatModule {}
