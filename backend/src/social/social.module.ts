import { Module } from '@nestjs/common';
import { ChatModule } from '../chat/chat.module';
import { ProfileModule } from '../profile/profile.module';
import { SocialController } from './social.controller';
import { SocialService } from './social.service';

@Module({
  imports: [ProfileModule, ChatModule],
  controllers: [SocialController],
  providers: [SocialService],
})
export class SocialModule {}
