import { IsString, Length } from 'class-validator';

export class GoogleSignInDto {
  /** Google ID token (JWT) obtained by the app for our OAuth client. */
  @IsString()
  @Length(20, 4096)
  idToken!: string;
}
