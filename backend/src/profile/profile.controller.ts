import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import {
  ProfileService,
  ProfileUpdateBody,
  RelationshipUpdateBody,
} from './profile.service';

@UseGuards(JwtAuthGuard)
@Controller('profile')
export class ProfileController {
  constructor(private readonly profiles: ProfileService) {}

  @Get('options')
  options() {
    return this.profiles.options();
  }

  /** The signed-in user's own profile (Page 15). */
  @Get('me')
  me(@Req() req: any) {
    return this.profiles.getMe(req.user.userId);
  }

  /** Edit profile (Page 17). */
  @Patch('me')
  updateMe(@Req() req: any, @Body() body: ProfileUpdateBody) {
    return this.profiles.updateMe(req.user.userId, body ?? {});
  }

  /** Relationship status, intentions and their visibility (Page 18). */
  @Post('me/relationship')
  updateRelationship(@Req() req: any, @Body() body: RelationshipUpdateBody) {
    return this.profiles.updateRelationship(req.user.userId, body ?? {});
  }

  /** Profile gallery (Page 16). */
  @Get('me/gallery')
  gallery(@Req() req: any) {
    return this.profiles.getGallery(req.user.userId);
  }

  @Post('me/gallery')
  addGalleryItem(@Req() req: any, @Body() body: { type?: string; dataUrl?: string }) {
    return this.profiles.addGalleryItem(req.user.userId, body ?? {});
  }

  @Patch('me/gallery/reorder')
  reorderGallery(@Req() req: any, @Body() body: { ids?: unknown }) {
    return this.profiles.reorderGallery(req.user.userId, body ?? {});
  }

  @Patch('me/gallery/privacy')
  galleryPrivacy(@Req() req: any, @Body() body: { visibility?: string }) {
    return this.profiles.setGalleryPrivacy(req.user.userId, body ?? {});
  }

  @Post('me/gallery/:id/avatar')
  setProfilePicture(@Req() req: any, @Param('id') id: string) {
    return this.profiles.setProfileMediaFromGallery(req.user.userId, id, 'avatar');
  }

  @Post('me/gallery/:id/cover')
  setCoverPicture(@Req() req: any, @Param('id') id: string) {
    return this.profiles.setProfileMediaFromGallery(req.user.userId, id, 'cover');
  }

  @Delete('me/gallery/:id')
  deleteGalleryItem(@Req() req: any, @Param('id') id: string) {
    return this.profiles.deleteGalleryItem(req.user.userId, id);
  }

  /** Someone else's profile, with privacy rules applied and a view recorded. */
  @Get('users/:username')
  publicProfile(@Req() req: any, @Param('username') username: string) {
    return this.profiles.getPublic(req.user.userId, username);
  }
}
