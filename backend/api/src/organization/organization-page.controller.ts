/**
 * Organization page HTTP surface. Reading a published page and searching
 * need no session; editing and the editor's preview do.
 */

import { Body, Controller, Get, Param, ParseUUIDPipe, Put, Query } from '@nestjs/common';

import { AuthenticatedCaller } from '../common/auth/auth.guard';
import { Caller } from '../common/auth/caller.decorator';
import { Public } from '../common/auth/public.decorator';

import { PageSearchDto, UpdateOrganizationPageDto } from './dto/organization-page.dto';
import { OrganizationPageService } from './organization-page.service';

@Controller('orgs')
export class OrganizationPageController {
  constructor(private readonly pages: OrganizationPageService) {}

  @Public()
  @Get('pages/search')
  search(@Query() dto: PageSearchDto) {
    return this.pages.search(dto.q);
  }

  @Public()
  @Get(':orgId/page')
  page(@Param('orgId', new ParseUUIDPipe()) orgId: string) {
    return this.pages.page(orgId, null);
  }

  /** The page as its owner or admin sees it, published or not. */
  @Get(':orgId/page/edit')
  editorView(
    @Param('orgId', new ParseUUIDPipe()) orgId: string,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.pages.page(orgId, caller.userId);
  }

  @Put(':orgId/page')
  update(
    @Param('orgId', new ParseUUIDPipe()) orgId: string,
    @Body() dto: UpdateOrganizationPageDto,
    @Caller() caller: AuthenticatedCaller,
  ) {
    return this.pages.update(caller.userId, orgId, dto);
  }
}
