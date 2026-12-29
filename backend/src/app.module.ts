import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { ThrottlerModule } from '@nestjs/throttler';
import { AuthModule } from './auth/auth.module';
import { PrismaModule } from './prisma/prisma.module';
import { SocialModule } from './social/social.module';
import { WalletModule } from './wallet/wallet.module';
import { RealtimeModule } from './realtime/realtime.module';
import { DiscoveryModule } from './discovery/discovery.module';
import { ProfileModule } from './profile/profile.module';
import { ChatModule } from './chat/chat.module';
import { CallsModule } from './calls/calls.module';
import { GiftsModule } from './gifts/gifts.module';
import { LiveModule } from './live/live.module';
import { VipModule } from './vip/vip.module';
import { RankingsModule } from './rankings/rankings.module';
import { NotificationsModule } from './notifications/notifications.module';
import { PrivacyModule } from './privacy/privacy.module';
import { SettingsModule } from './settings/settings.module';
import { AdminModule } from './admin/admin.module';
import { EconomyModule } from './economy/economy.module';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true }),
    ThrottlerModule.forRoot([{ ttl: 60_000, limit: 60 }]),
    PrismaModule,
    AuthModule,
    SocialModule,
    WalletModule,
    RealtimeModule,
    DiscoveryModule,
    ProfileModule,
    ChatModule,
    CallsModule,
    GiftsModule,
    LiveModule,
    VipModule,
    RankingsModule,
    NotificationsModule,
    PrivacyModule,
    SettingsModule,
    AdminModule,
    EconomyModule,
  ],
})
export class AppModule {}
