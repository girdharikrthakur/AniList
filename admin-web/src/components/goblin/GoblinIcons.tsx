import React from 'react';
import {
  IconBookmarkRibbon,
  IconCompass,
  IconFlame,
  IconGoblinConspiracy,
  IconGoblinCrest,
  IconLayers,
  IconZap,
  type IconProps,
} from '../MinimalistIcons';
import type { GoblinTabIconKey } from '../../types/admin';

export type GoblinIconCategory = 'kin' | 'weapon' | 'relic';

export interface GoblinIconMeta {
  key: GoblinTabIconKey;
  label: string;
  category: GoblinIconCategory;
  description: string;
  render: (props: IconProps) => React.ReactElement;
}

const GoblinSvg: React.FC<IconProps & { children: React.ReactNode }> = ({
  className = 'w-4 h-4',
  size = 18,
  children,
  ...props
}) => (
  <svg
    width={size}
    height={size}
    viewBox="0 0 24 24"
    fill="none"
    stroke="currentColor"
    strokeWidth="1.65"
    strokeLinecap="round"
    strokeLinejoin="round"
    className={className}
    {...props}
  >
    {children}
  </svg>
);

export const IconGoblinGrunt: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M7 9L2 6.5L5.5 11.5C5.2 14.8 7.6 18.8 12 20C16.4 18.8 18.8 14.8 18.5 11.5L22 6.5L17 9C15.6 7.4 13.9 6.6 12 6.6C10.1 6.6 8.4 7.4 7 9Z" />
    <path d="M8.5 12L10.4 13" />
    <path d="M15.5 12L13.6 13" />
    <path d="M9.5 16.2C11 17 13 17 14.5 16.2" />
  </GoblinSvg>
);

export const IconHobgoblinHelm: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M5 7L3.5 3.5L7.5 5.5H16.5L20.5 3.5L19 7V15.5L15.5 20H8.5L5 15.5Z" />
    <path d="M7.5 10.5H16.5" />
    <path d="M12 10.5V17.5" />
    <path d="M9 13.5H10.5" />
    <path d="M13.5 13.5H15" />
  </GoblinSvg>
);

export const IconGoblinKing: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M5.5 9.5L7 4.2L10 7.2L12 3.2L14 7.2L17 4.2L18.5 9.5" />
    <path d="M5.5 9.5L2.2 8.2L5 12.2C5.2 16 8 19.3 12 20.4C16 19.3 18.8 16 19 12.2L21.8 8.2L18.5 9.5Z" />
    <path d="M8.8 13.2L10.6 14" />
    <path d="M15.2 13.2L13.4 14" />
    <path d="M9.8 17.2H14.2" />
  </GoblinSvg>
);

export const IconBugbearBrute: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M5 10.5L3 8L5.8 7.5L7 5.2L9.5 6L12 4.5L14.5 6L17 5.2L18.2 7.5L21 8L19 10.5C19.5 15 17 19.2 12 20C7 19.2 4.5 15 5 10.5Z" />
    <path d="M7.5 10.5H10.5" />
    <path d="M13.5 10.5H16.5" />
    <path d="M8 17.4L9 14" />
    <path d="M16 17.4L15 14" />
    <path d="M10.2 16.5H13.8" />
  </GoblinSvg>
);

export const IconGoblinShaman: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M6 7.5C4.2 5.8 3.8 3.6 5.5 2.5C6.8 4 8.2 5.2 9.5 6.2H14.5C15.8 5.2 17.2 4 18.5 2.5C20.2 3.6 19.8 5.8 18 7.5L19 13L15.8 16.5L14.5 19.8H9.5L8.2 16.5L5 13Z" />
    <circle cx="9.2" cy="11.5" r="1.4" />
    <circle cx="14.8" cy="11.5" r="1.4" />
    <circle cx="12" cy="8.2" r="0.9" fill="currentColor" stroke="none" />
    <path d="M12 16.5V19.5" />
  </GoblinSvg>
);

export const IconGoblinTinker: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M5 9.5L2.2 8L4.5 11.8" />
    <path d="M19 9.5L21.8 8L19.5 11.8" />
    <path d="M6 10V7.5C6 5.2 8.7 4 12 4C15.3 4 18 5.2 18 7.5V10" />
    <circle cx="8.5" cy="12.5" r="3.2" />
    <circle cx="15.5" cy="12.5" r="3.2" />
    <path d="M11.7 12.2H12.3" />
    <path d="M6.8 16.2C8.2 18.6 10 19.8 12 20C14 19.8 15.8 18.6 17.2 16.2" />
  </GoblinSvg>
);

export const IconGoblinScout: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M12 3L4.5 12L6.2 19.5H17.8L19.5 12Z" />
    <path d="M4.8 11L2.2 9.5L5.5 9" />
    <path d="M19.2 11L21.8 9.5L18.5 9" />
    <path d="M8 13.5H10.5" />
    <path d="M13.5 13.5H16" />
    <path d="M9.2 17L12 15.5L14.8 17" />
  </GoblinSvg>
);

export const IconGoblinBerserker: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M4.5 6.5L2.5 3.5L7.5 5.2L12 3.5L16.5 5.2L21.5 3.5L19.5 6.5L17.5 14L12 17.5L6.5 14Z" />
    <path d="M8.5 9.5L10.5 11" />
    <path d="M15.5 9.5L13.5 11" />
    <path d="M15 7.5L12.5 13.5" />
    <path d="M3.5 19.5L7 16.5L12 20L17 16.5L20.5 19.5" />
  </GoblinSvg>
);

export const IconGoblinScimitar: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M19.5 3.2C14.8 4.2 11 7.2 8.2 12.2L11.5 15.5C15.8 13 18.8 9.2 19.5 3.2Z" />
    <path d="M12 6.8L13.6 7.8L13.1 9.5" />
    <path d="M6.8 11.2L12.8 17.2" />
    <path d="M9 14.5L5 18.5" />
    <circle cx="4.2" cy="19.3" r="1.3" />
  </GoblinSvg>
);

export const IconGoblinDaggers: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M4.2 4L14.5 14.3" />
    <path d="M4.2 4L6.2 8.8L8.8 6.2Z" />
    <path d="M12.5 15.8L16.2 12.1" />
    <path d="M15 14.8L18.8 18.6" />
    <path d="M19.8 4L9.5 14.3" />
    <path d="M19.8 4L15.2 6.2L17.8 8.8Z" />
    <path d="M11.5 15.8L7.8 12.1" />
    <path d="M9 14.8L5.2 18.6" />
    <path d="M12 18.2C12 18.2 10.6 20 12 21.2C13.4 20 12 18.2 12 18.2Z" />
  </GoblinSvg>
);

export const IconSpikedClub: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M4.5 19.5L8.5 15.5L15 5.8C16.2 4.2 18.5 4.2 19.6 5.4C20.8 6.6 20.5 8.8 19 10L9.2 16.2L5.5 20Z" />
    <path d="M13 6L11.2 4.2" />
    <path d="M15.8 4.6L15.5 2.5" />
    <path d="M19.8 8.6L21.8 9" />
    <path d="M17.5 11.4L19.5 13" />
  </GoblinSvg>
);

export const IconWarlordCleaver: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M9.5 3.5H19.5V12.5L17.2 13.8L16 12L14 14.5L9.5 14.5V3.5Z" />
    <circle cx="16.5" cy="6.5" r="1.2" />
    <path d="M9.5 14.5L5.2 18.8L6.8 20.4L11 16" />
    <path d="M8.2 13.2L12.2 17.2" />
  </GoblinSvg>
);

export const IconShamanStaff: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M5.5 21L13.5 9.5" />
    <path d="M11 8.5C9.5 6.8 9.8 4.2 11.8 3.2C12.2 4.8 13.2 5.6 14.5 5.6C15.8 5.6 17 4.8 17.4 3.2C19.2 4.2 19.4 6.8 17.8 8.6L16.5 11.2H12.5Z" />
    <circle cx="13.3" cy="7.8" r="0.8" fill="currentColor" stroke="none" />
    <circle cx="15.9" cy="7.8" r="0.8" fill="currentColor" stroke="none" />
    <path d="M9.2 13.2L11.8 15" />
    <path d="M11.8 15V18" />
  </GoblinSvg>
);

export const IconGoblinBomb: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <circle cx="10.8" cy="14.2" r="6.5" />
    <path d="M13.8 8.3L15.6 6.5L17.6 8.5L15.8 10.3" />
    <path d="M16.6 7.5C18.2 5.8 18.2 3.8 19.8 3.2" />
    <path d="M21 5.5C21.5 6.2 21.6 7 21.2 7.8" />
    <path d="M7.5 13C7.8 11.4 9.1 10.2 10.8 10" />
  </GoblinSvg>
);

export const IconGoblinShortbow: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M6.2 3.5C13.8 6.5 13.8 17.5 6.2 20.5" />
    <path d="M6.2 3.5V20.5" />
    <path d="M3.5 12H20.5" />
    <path d="M17.2 9.5L20.5 12L17.2 14.5" />
    <path d="M3.5 10.2L5.2 12L3.5 13.8" />
  </GoblinSvg>
);

export const IconHandCrossbow: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M5 9.5C8.5 5 15.5 5 19 9.5" />
    <path d="M5 9.5L12 13.2L19 9.5" />
    <path d="M12 3.5V20.5" />
    <path d="M10.2 5.5L12 3.2L13.8 5.5" />
    <path d="M9.8 17.5H14.2" />
  </GoblinSvg>
);

export const IconTribeWarHorn: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M3.5 18.2C9.5 17.8 14.2 13.8 17.2 4.5L20.2 11.2C16.2 16.6 10.5 19.6 4.2 20.2Z" />
    <path d="M11 14.8L12.6 17.4" />
    <path d="M19.8 5.2C21 6.2 21.6 7.6 21.4 9" />
    <path d="M21 3C22.4 4.2 23 6.1 22.8 8" />
  </GoblinSvg>
);

export const IconSpikedBuckler: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <circle cx="12" cy="12" r="8.5" />
    <circle cx="12" cy="12" r="2.6" />
    <circle cx="12" cy="6.2" r="0.7" fill="currentColor" stroke="none" />
    <circle cx="17.8" cy="12" r="0.7" fill="currentColor" stroke="none" />
    <circle cx="12" cy="17.8" r="0.7" fill="currentColor" stroke="none" />
    <circle cx="6.2" cy="12" r="0.7" fill="currentColor" stroke="none" />
    <path d="M16.2 5.8L14.2 7.8" />
  </GoblinSvg>
);

export const IconHorsechopperSpear: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M3.8 20.2L18.2 5.8" />
    <path d="M15.8 5L20.5 3.5L19 8.2L16.2 6.8Z" />
    <path d="M14.2 9.8C11.2 10.2 9.8 7.5 11.5 5.5" />
    <path d="M12.2 11.8L14.4 14" />
  </GoblinSvg>
);

export const IconIronCrown: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M3.5 18.5H20.5V15.5H3.5Z" />
    <path d="M4 15.5L5.8 6.5L9.8 11.2L12 5L14.2 11.2L18.2 6.5L20 15.5" />
    <path d="M12 10.5L13.4 12.5L12 14.5L10.6 12.5Z" />
  </GoblinSvg>
);

export const IconPotionFlask: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M9.5 3.5H14.5" />
    <path d="M10.2 3.5V8.2L6.4 13.5C5.2 15.2 6 19.5 9.2 20.5H14.8C18 19.5 18.8 15.2 17.6 13.5L13.8 8.2V3.5" />
    <path d="M7.2 14.5C9 13.5 11 15.5 12.8 14.5C14.5 13.6 15.8 14.6 16.8 14.5" />
    <circle cx="10.2" cy="17.2" r="0.8" fill="currentColor" stroke="none" />
  </GoblinSvg>
);

export const IconTreasureChest: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M3.5 10.5C3.5 6.8 6.5 5 12 5C17.5 5 20.5 6.8 20.5 10.5V18.8H3.5Z" />
    <path d="M3.5 11.2H20.5" />
    <path d="M7.5 5.6V18.8" />
    <path d="M16.5 5.6V18.8" />
    <rect x="10.6" y="10" width="2.8" height="3.2" rx="0.6" />
  </GoblinSvg>
);

export const IconLootPouch: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M8.5 7.5L6.8 4L10.2 5.2L12 3.5L13.8 5.2L17.2 4L15.5 7.5" />
    <path d="M8 8.8H16" />
    <path d="M8.5 8.8C5.8 11.2 5 15.5 7 18.5C8.5 20 15.5 20 17 18.5C19 15.5 18.2 11.2 15.5 8.8" />
    <circle cx="12" cy="14.5" r="2.2" />
  </GoblinSvg>
);

export const IconDungeonTorch: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M12 2.8C15 5.6 15.8 8.8 12 10.5C8.2 8.8 9 5.6 12 2.8Z" />
    <path d="M9.5 11.8H14.5L13.4 20.8H10.6Z" />
    <path d="M10.2 15.2H13.8" />
  </GoblinSvg>
);

export const IconSkeletonKey: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M3.2 12L6.8 8.4L10.4 12L6.8 15.6Z" />
    <path d="M10.4 12H20.8" />
    <path d="M16.2 12V16.2" />
    <path d="M19.2 12V15.2" />
    <circle cx="6.8" cy="12" r="0.8" fill="currentColor" stroke="none" />
  </GoblinSvg>
);

export const IconGoblinBanner: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M6 3V21" />
    <path d="M6 4.5H19L16 8.5L19 12.5H6Z" />
    <path d="M10.5 7V10" />
  </GoblinSvg>
);

export const IconRaidCampfire: React.FC<IconProps> = (props) => (
  <GoblinSvg {...props}>
    <path d="M12 3.2C14.8 6.5 16.5 9.2 15.2 12.2C14.4 13.8 13.2 14.5 12 14.5C9.5 14.5 8 12.2 8.8 9.2C9.5 6.8 10.8 4.8 12 3.2Z" />
    <path d="M4.5 20L19.5 16.5" />
    <path d="M4.5 16.5L19.5 20" />
  </GoblinSvg>
);

export const GOBLIN_TAB_ICON_CATALOG: readonly GoblinIconMeta[] = [
  // Goblin Kin & Ranks
  {
    key: 'goblin',
    label: 'Goblin',
    category: 'kin',
    description: 'Goblin Grunt (Scouts & Raiders)',
    render: (p) => <IconGoblinGrunt {...p} />,
  },
  {
    key: 'hobgoblin',
    label: 'Hobgoblin',
    category: 'kin',
    description: 'Hobgoblin Centurion Helmet',
    render: (p) => <IconHobgoblinHelm {...p} />,
  },
  {
    key: 'goblin_king',
    label: 'Goblin King',
    category: 'kin',
    description: 'Crowned Goblin Warlord Apex',
    render: (p) => <IconGoblinKing {...p} />,
  },
  {
    key: 'bugbear',
    label: 'Bugbear',
    category: 'kin',
    description: 'Bugbear Tusked Enforcer',
    render: (p) => <IconBugbearBrute {...p} />,
  },
  {
    key: 'goblin_shaman',
    label: 'Shaman',
    category: 'kin',
    description: 'Horned Skull-Mask Shaman',
    render: (p) => <IconGoblinShaman {...p} />,
  },
  {
    key: 'goblin_tinker',
    label: 'Tinker',
    category: 'kin',
    description: 'Goggled Alchemist Tinker',
    render: (p) => <IconGoblinTinker {...p} />,
  },
  {
    key: 'goblin_scout',
    label: 'Stalker',
    category: 'kin',
    description: 'Hooded Shadow Stalker',
    render: (p) => <IconGoblinScout {...p} />,
  },
  {
    key: 'goblin_berserker',
    label: 'Berserker',
    category: 'kin',
    description: 'Scarred Goblin Champion',
    render: (p) => <IconGoblinBerserker {...p} />,
  },
  {
    key: 'crest',
    label: 'Guild Crest',
    category: 'kin',
    description: 'Goblin Guild Emblem',
    render: (p) => <IconGoblinCrest {...p} />,
  },

  // Weapons & Arsenal
  {
    key: 'scimitar',
    label: 'Scimitar',
    category: 'weapon',
    description: 'Jagged Curved Goblin Blade',
    render: (p) => <IconGoblinScimitar {...p} />,
  },
  {
    key: 'twin_daggers',
    label: 'Daggers',
    category: 'weapon',
    description: 'Crossed Venom Shivs',
    render: (p) => <IconGoblinDaggers {...p} />,
  },
  {
    key: 'spiked_club',
    label: 'Greatclub',
    category: 'weapon',
    description: 'Spiked Timber Warclub',
    render: (p) => <IconSpikedClub {...p} />,
  },
  {
    key: 'cleaver',
    label: 'Cleaver',
    category: 'weapon',
    description: 'Warlord Heavy Cleaver',
    render: (p) => <IconWarlordCleaver {...p} />,
  },
  {
    key: 'totem_staff',
    label: 'Totem Staff',
    category: 'weapon',
    description: 'Shaman Skull Totem Staff',
    render: (p) => <IconShamanStaff {...p} />,
  },
  {
    key: 'goblin_bomb',
    label: 'Firebomb',
    category: 'weapon',
    description: 'Volatile Alchemical Bomb',
    render: (p) => <IconGoblinBomb {...p} />,
  },
  {
    key: 'shortbow',
    label: 'Shortbow',
    category: 'weapon',
    description: 'Recurve Poison Shortbow',
    render: (p) => <IconGoblinShortbow {...p} />,
  },
  {
    key: 'crossbow',
    label: 'Crossbow',
    category: 'weapon',
    description: 'Repeating Hand-Crossbow',
    render: (p) => <IconHandCrossbow {...p} />,
  },
  {
    key: 'war_horn',
    label: 'War Horn',
    category: 'weapon',
    description: 'Horde Rallying Horn',
    render: (p) => <IconTribeWarHorn {...p} />,
  },
  {
    key: 'buckler',
    label: 'Buckler',
    category: 'weapon',
    description: 'Riveted Scrap Shield',
    render: (p) => <IconSpikedBuckler {...p} />,
  },
  {
    key: 'spear',
    label: 'Horsechopper',
    category: 'weapon',
    description: 'Hooked Goblin Polearm',
    render: (p) => <IconHorsechopperSpear {...p} />,
  },

  // Hoard, Relics & Signs
  {
    key: 'iron_crown',
    label: 'Iron Crown',
    category: 'relic',
    description: 'Spiked Horde Crown',
    render: (p) => <IconIronCrown {...p} />,
  },
  {
    key: 'potion_flask',
    label: 'Toxin Vial',
    category: 'relic',
    description: 'Bubbling Alchemy Flask',
    render: (p) => <IconPotionFlask {...p} />,
  },
  {
    key: 'treasure_chest',
    label: 'Loot Chest',
    category: 'relic',
    description: 'Iron-Bound Stash Vault',
    render: (p) => <IconTreasureChest {...p} />,
  },
  {
    key: 'loot_pouch',
    label: 'Coin Sack',
    category: 'relic',
    description: 'Cinched Gold Pouch',
    render: (p) => <IconLootPouch {...p} />,
  },
  {
    key: 'dungeon_torch',
    label: 'Torch',
    category: 'relic',
    description: 'Cave Sconce Torch',
    render: (p) => <IconDungeonTorch {...p} />,
  },
  {
    key: 'skeleton_key',
    label: 'Vault Key',
    category: 'relic',
    description: 'Secret Stash Key',
    render: (p) => <IconSkeletonKey {...p} />,
  },
  {
    key: 'goblin_banner',
    label: 'War Banner',
    category: 'relic',
    description: 'Forked Tribe Pennant',
    render: (p) => <IconGoblinBanner {...p} />,
  },
  {
    key: 'campfire',
    label: 'Campfire',
    category: 'relic',
    description: 'Raider Campfire',
    render: (p) => <IconRaidCampfire {...p} />,
  },
  {
    key: 'conspiracy_web',
    label: 'Red-Yarn',
    category: 'relic',
    description: 'Conspiracy Evidence Web',
    render: (p) => <IconGoblinConspiracy {...p} />,
  },
  {
    key: 'flame',
    label: 'Flame',
    category: 'relic',
    description: 'Trending Fire',
    render: (p) => <IconFlame {...p} />,
  },
  {
    key: 'compass',
    label: 'Compass',
    category: 'relic',
    description: 'Discovery Compass',
    render: (p) => <IconCompass {...p} />,
  },
  {
    key: 'bolt',
    label: 'Bolt',
    category: 'relic',
    description: 'Chaos Voltage',
    render: (p) => <IconZap {...p} />,
  },
  {
    key: 'bookmark',
    label: 'Ribbon',
    category: 'relic',
    description: 'Bookmark Vault',
    render: (p) => <IconBookmarkRibbon {...p} />,
  },
  {
    key: 'layers',
    label: 'Stacks',
    category: 'relic',
    description: 'Stacked Curations',
    render: (p) => <IconLayers {...p} />,
  },
];

const ICON_MAP = new Map<string, GoblinIconMeta>(
  GOBLIN_TAB_ICON_CATALOG.map((item) => [item.key, item])
);

export function getGoblinTabIconMeta(iconKey: string): GoblinIconMeta {
  return ICON_MAP.get(iconKey) ?? GOBLIN_TAB_ICON_CATALOG[0];
}

export function renderGoblinTabIcon(
  iconKey: string,
  className = 'w-4 h-4',
  size = 18
): React.ReactElement {
  const meta = getGoblinTabIconMeta(iconKey);
  return meta.render({ className, size });
}
