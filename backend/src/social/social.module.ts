import { Module } from '@nestjs/common';
import { ChatModule } from '../chat/chat.module';
import { ProfileModule } from '../profile/profile.module';
import { SocialCommunityController } from './social-community.controller';
import { SocialController } from './social.controller';
import { SocialService } from './social.service';

@Module({
  imports: [ProfileModule, ChatModule],
  controllers: [SocialController, SocialCommunityController],
  providers: [SocialService],
})
export class SocialModule {}
