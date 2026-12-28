import type { SoundId, ThemeName } from '../catalog';
import type { Recipe } from '../types';
import { crystal } from './crystal';
import { cyberpunk } from './cyberpunk';
import { dream } from './dream';
import { felt } from './felt';
import { mechanical } from './mechanical';
import { modern } from './modern';
import { organic } from './organic';
import { retro } from './retro';
import { vintage } from './vintage';
import { wa } from './wa';

export const RECIPES: Readonly<Record<ThemeName, Readonly<Record<SoundId, Recipe>>>> = {
  modern,
  organic,
  retro,
  cyberpunk,
  felt,
  mechanical,
  wa,
  crystal,
  vintage,
  dream,
};
