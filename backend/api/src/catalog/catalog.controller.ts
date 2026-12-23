/**
 * Catalog HTTP surface.
 *
 * Thin by design, same rationale as OrderController: compliance and pricing
 * rules live in CatalogService so they are testable without HTTP.
 */

import {
  Body,
  Controller,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Post,
  Query,
} from '@nestjs/common';

import { AuthenticatedCaller } from '../common/auth/auth.guard';
import { Caller } from '../common/auth/caller.decorator';
import { Public } from '../common/auth/public.decorator';

import {
  CatalogService,
  CategoryView,
  CreatedListing,
  NearbyListing,
  OwnerListing,
} from './catalog.service';
import { CreateListingDto } from './dto/create-listing.dto';
import { SearchListingsDto } from './dto/search-listings.dto';

@Controller('catalog/listings')
export class CatalogController {
  constructor(private readonly catalog: CatalogService) {}

  @Post()
  @HttpCode(201)
  async create(
    @Body() dto: CreateListingDto,
    @Caller() caller: AuthenticatedCaller,
  ): Promise<CreatedListing> {
    return this.catalog.createListing({
      // From the verified session, never from the body: reading it from the
      // request would let any client publish under any merchant's identity.
      ownerRoleId: caller.activeRoleId,
      type: dto.type,
      categoryId: dto.categoryId,
      titleBn: dto.titleBn,
      titleEn: dto.titleEn,
      descriptionBn: dto.descriptionBn,
      descriptionEn: dto.descriptionEn,
      priceBdtPoisha: dto.priceBdtPoisha,
      readyToShip: dto.readyToShip,
      stockQty: dto.stockQty,
    });
  }

  /** The seller's own listings (the session's active merchant role). */
  @Get('mine')
  async mine(@Caller() caller: AuthenticatedCaller): Promise<OwnerListing[]> {
    return this.catalog.mine(caller.activeRoleId);
  }

  /** A seller's active listings, shown on their public page. */
  @Public()
  @Get('by-owner/:roleId')
  async byOwner(
    @Param('roleId', new ParseUUIDPipe()) roleId: string,
  ): Promise<OwnerListing[]> {
    return this.catalog.byOwner(roleId);
  }

  // Public: browsing/discovery happens before login, same as any storefront.
  @Public()
  @Get('nearby')
  async nearby(@Query() dto: SearchListingsDto): Promise<NearbyListing[]> {
    return this.catalog.searchNearby(dto);
  }
}

@Controller('catalog/categories')
export class CategoryController {
  constructor(private readonly catalog: CatalogService) {}

  @Public()
  @Get()
  async list(): Promise<CategoryView[]> {
    return this.catalog.categories();
  }
}
