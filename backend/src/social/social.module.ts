import { Module } from '@nestjs/common';
import { ProfileModule } from '../profile/profile.module';
import { SocialController } from './social.controller';
import { SocialService } from './social.service';

@Module({
  imports: [ProfileModule],
  controllers: [SocialController],
  providers: [SocialService],
})
export class SocialModule {}
