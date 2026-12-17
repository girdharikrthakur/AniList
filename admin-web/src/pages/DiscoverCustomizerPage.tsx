import React, { useState, useMemo } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  IconSliders,
  IconLayers,
  IconPlus,
  IconTrash,
  IconArrowUp,
  IconArrowDown,
  IconSpotlights,
  IconDatabase,
  IconCheckCircle,
  IconAlertTriangle,
  IconX,
  IconSearchOff,
  IconSync,
  IconFlame,
  IconSwords,
  IconHeart,
  IconCoffee,
  IconRocket,
  IconPortal,
  IconGamepad,
  IconTrophyCup,
  IconCrown,
  IconTv,
  IconCalendar,
  IconMusic,
  IconSkull,
  IconBrain,
  IconBookOpen,
  IconGhost,
  IconDiamondGem,
  IconCrosshair,
  IconPalette,
  IconLightning,
  IconGlobe,
  IconSpark,
  IconCompass,
  IconFilm,
  IconProps,
} from '../components/MinimalistIcons';
import { adminApi, resolveMediaUrl } from '../lib/api';
import { extractErrorMessage } from '../lib/errorUtils';
import { CustomSelect } from '../components/CustomDropdown';
import { Tooltip } from '../components/CustomTooltip';
import { useConfirm } from '../components/ConfirmModal';

export interface DiscoverRailItem {
  id: string;
  title: string;
  type: 'builtin' | 'genre' | 'custom';
  genre?: string;
  tags?: string[];
  enabled: boolean;
  limit: number;
  unlimited?: boolean;
  icon?: string;
}

export interface RailIconOption {
  id: string;
  label: string;
  icon: React.FC<IconProps>;
}

export const RAIL_ICON_OPTIONS: RailIconOption[] = [
  { id: 'flame', label: 'Trending & Hot', icon: IconFlame },
  { id: 'swords', label: 'Action & Combat', icon: IconSwords },
  { id: 'heart', label: 'Romance & Drama', icon: IconHeart },
  { id: 'coffee', label: 'Slice of Life & Relaxing', icon: IconCoffee },
  { id: 'rocket', label: 'Sci-Fi & Cyberpunk', icon: IconRocket },
  { id: 'portal', label: 'Isekai & Reincarnation', icon: IconPortal },
  { id: 'gamepad', label: 'Gaming & Virtual Reality', icon: IconGamepad },
  { id: 'trophy', label: 'Top Rated & Acclaimed', icon: IconTrophyCup },
  { id: 'crown', label: 'Masterpiece & Classics', icon: IconCrown },
  { id: 'tv', label: 'Seasonal Broadcast', icon: IconTv },
  { id: 'calendar', label: 'Weekly Airing Schedule', icon: IconCalendar },
  { id: 'music', label: 'Music & Idol Concerts', icon: IconMusic },
  { id: 'skull', label: 'Horror & Survival', icon: IconSkull },
  { id: 'brain', label: 'Psychological & Mystery', icon: IconBrain },
  { id: 'book', label: 'Manga & Light Novels', icon: IconBookOpen },
  { id: 'ghost', label: 'Supernatural & Yokai', icon: IconGhost },
  { id: 'diamond', label: 'Hidden Gems', icon: IconDiamondGem },
  { id: 'target', label: 'Tournaments & Martial Arts', icon: IconCrosshair },
  { id: 'palette', label: 'Artistry & Studio Showcase', icon: IconPalette },
  { id: 'lightning', label: 'Super Power & Hype', icon: IconLightning },
  { id: 'globe', label: 'Global Hits & Worldwide', icon: IconGlobe },
  { id: 'spark', label: 'Magic & Fantasy Wonders', icon: IconSpark },
  { id: 'compass', label: 'Adventure & Exploration', icon: IconCompass },
  { id: 'film', label: 'Cinematic Movies & OVAs', icon: IconFilm },
];

export function resolveRailIconComponent(iconId?: string, fallbackId?: string): React.FC<IconProps> {
  const targetId = (iconId || '').toLowerCase();
  const match = RAIL_ICON_OPTIONS.find((o) => o.id === targetId);
  if (match) return match.icon;

  const fId = (fallbackId || '').toLowerCase();
  if (fId === 'trending') return IconFlame;
  if (fId === 'seasonal') return IconCalendar;
  if (fId === 'top_rated') return IconTrophyCup;
  if (fId.includes('action')) return IconSwords;
  if (fId.includes('romance')) return IconHeart;
  if (fId.includes('slice')) return IconCoffee;
  if (fId.includes('psych')) return IconBrain;
  if (fId.includes('sci')) return IconRocket;
  return IconSliders;
}

export const RELATED_TAGS_MAP: Record<string, string[]> = {
  // Popular Tropes & Themes
  Isekai: ['Reincarnation', 'Fantasy', 'Magic', 'Parallel World', 'Overpowered MC', 'Video Games'],
  'Time Travel': ['Sci-Fi', 'Mystery', 'Psychological', 'Parallel World', 'Thriller', 'Time Loop'],
  Cyberpunk: ['Sci-Fi', 'Dystopian', 'Artificial Intelligence', 'High-Tech', 'Mecha', 'Crime'],
  'Post-Apocalyptic': ['Dystopian', 'Survival', 'Wasteland', 'Sci-Fi', 'Zombies', 'Cyberpunk'],
  'Super Power': ['Superheroes', 'Action', 'Shounen', 'School', 'Urban Fantasy', 'Martial Arts'],
  Magic: ['Fantasy', 'Magic School', 'Mages', 'Supernatural', 'Isekai', 'Alchemy'],
  'Urban Fantasy': ['Supernatural', 'Modern Fantasy', 'Magic', 'Demons', 'Action', 'Secret Organization'],
  Swordplay: ['Samurai', 'Martial Arts', 'Action', 'Fantasy', 'Historical', 'Tournaments'],
  'Martial Arts': ['Hand to Hand', 'Action', 'Tournaments', 'Shounen', 'Kung Fu', 'Training'],
  Military: ['War', 'Action', 'Guns', 'Mecha', 'Strategy', 'Historical'],
  Historical: ['Samurai', 'Feudal Japan', 'Swordplay', 'War', 'Mythology', 'Period Drama'],
  Survival: ['Death Game', 'Psychological', 'Post-Apocalyptic', 'Thriller', 'Horror', 'Action'],
  Demons: ['Supernatural', 'Dark Fantasy', 'Exorcism', 'Mythology', 'Yokai', 'Action'],
  Vampire: ['Supernatural', 'Dark Fantasy', 'Blood', 'Gothic', 'Gore', 'Urban Fantasy'],
  Vampires: ['Supernatural', 'Dark Fantasy', 'Blood', 'Gothic', 'Gore', 'Urban Fantasy'],
  Gore: ['Horror', 'Supernatural', 'Dark Fantasy', 'Action', 'Psychological', 'Thriller'],
  Space: ['Sci-Fi', 'Mecha', 'Space Opera', 'Aliens', 'Exploration', 'Adventure'],
  Mythology: ['Gods', 'Folklore', 'Supernatural', 'Fantasy', 'Historical', 'Yokai'],
  Revenge: ['Anti-Hero', 'Dark Fantasy', 'Action', 'Thriller', 'Drama', 'Psychological'],
  Crime: ['Detective', 'Police', 'Mystery', 'Mafia', 'Psychological', 'Thriller'],
  Detective: ['Mystery', 'Police', 'Crime', 'Investigation', 'Deduction', 'Suspense'],
  'Anti-Hero': ['Dark Fantasy', 'Psychological', 'Revenge', 'Action', 'Villain Protagonist', 'Thriller'],
  'Video Games': ['Virtual Reality', 'Isekai', 'MMORPG', 'Fantasy', 'Action', 'Overpowered MC'],
  Dystopian: ['Cyberpunk', 'Post-Apocalyptic', 'Sci-Fi', 'Rebellion', 'Psychological', 'Totalitarianism'],

  // Core Story Genres
  Action: ['Martial Arts', 'Super Power', 'Military', 'Swordplay', 'Adventure', 'Battle'],
  Adventure: ['Exploration', 'Treasure Hunting', 'Fantasy', 'Quests', 'Survival', 'Journey'],
  Comedy: ['Parody', 'Slapstick', 'School', 'Satire', 'Gag Humor', 'Rom-Com'],
  Drama: ['Coming of Age', 'Tragedy', 'Relationships', 'Melodrama', 'Psychological', 'Family'],
  Ecchi: ['Comedy', 'Harem', 'Romance', 'School', 'Fanservice'],
  Fantasy: ['Magic', 'Mythology', 'Monsters', 'Dragons', 'Swordplay', 'Medieval'],
  Horror: ['Gore', 'Supernatural', 'Survival', 'Psychological', 'Zombies', 'Ghosts'],
  'Mahou Shoujo': ['Magical Girls', 'Magic', 'Transformation', 'Fantasy', 'Drama', 'Friendship'],
  Mecha: ['Sci-Fi', 'Pilots', 'Military', 'Space', 'Post-Apocalyptic', 'Robots'],
  Music: ['Idols', 'Bands', 'School', 'Performing Arts', 'Singing', 'Concerts'],
  Mystery: ['Detective', 'Police', 'Crime', 'Investigation', 'Suspense', 'Secrets'],
  Psychological: ['Thriller', 'Mind Games', 'Mystery', 'Crime', 'Detective', 'Dystopian'],
  Romance: ['Drama', 'School', 'Comedy', 'Love Polygon', 'Coming of Age', 'Shoujo'],
  'Sci-Fi': ['Space', 'Time Travel', 'Aliens', 'Mecha', 'Cyberpunk', 'Post-Apocalyptic'],
  'Slice of Life': ['School', 'Iyashikei', 'Cute Girls', 'Workplace', 'Gourmet', 'Rural'],
  Sports: ['Basketball', 'Soccer', 'Volleyball', 'Athletics', 'Tournaments', 'School'],
  Supernatural: ['Yokai', 'Demons', 'Spirits', 'Exorcism', 'Magic', 'Mythology'],
  Thriller: ['Psychological', 'Suspense', 'Crime', 'Mystery', 'Survival', 'Conspiracy'],
  Tragedy: ['Drama', 'War', 'Death', 'Psychological', 'Coming of Age', 'Tearjerker'],

  // Demographics & Target Audience
  Shounen: ['Action', 'Tournaments', 'Martial Arts', 'Friendship', 'Super Power', 'Adventure'],
  Seinen: ['Psychological', 'Mature', 'Action', 'Drama', 'Thriller', 'Philosophy'],
  Shoujo: ['Romance', 'School', 'Drama', 'Bishounen', 'Coming of Age', 'Love Triangle'],
  Josei: ['Adult Romance', 'Workplace', 'Drama', 'Slice of Life', 'Realism', 'Relationships'],
  Kids: ['Adventure', 'Comedy', 'Family', 'Fantasy', 'Animals', 'Magic'],
  'Coming of Age': ['Youth', 'School', 'Drama', 'Friendship', 'Romance', 'Growing Up'],

  // Setting & Lifestyle
  School: ['High School', 'Coming of Age', 'Youth', 'School Club', 'Romance', 'Comedy'],
  Workplace: ['Office', 'Adult Life', 'Slice of Life', 'Comedy', 'Romance', 'Work'],
  College: ['Young Adults', 'Campus Life', 'Romance', 'Coming of Age', 'Slice of Life', 'Drama'],
  Idols: ['Music', 'Singing', 'Dancing', 'Performing Arts', 'Friendship', 'Competitions'],
  Athletics: ['Sports', 'Track and Field', 'School', 'Tournaments', 'Training', 'Youth'],
  Gourmet: ['Cooking', 'Food', 'Iyashikei', 'Slice of Life', 'Restaurant', 'Comedy'],
  'Otaku Culture': ['Anime Culture', 'Gaming', 'Cosplay', 'Comedy', 'Parody', 'Rom-Com'],
  Travel: ['Journey', 'Adventure', 'Exploration', 'Iyashikei', 'Road Trip', 'Nature'],
  Iyashikei: ['Healing', 'Relaxing', 'Calm', 'Nature', 'Slice of Life', 'Cute Girls'],

  // Romance & Relationships
  'Rom-Com': ['Romantic Comedy', 'Love Confession', 'School', 'Tsundere', 'Harem', 'Slice of Life'],
  Harem: ['Romance', 'Comedy', 'School', 'Ecchi', 'Love Polygon', 'Bishoujo'],
  'Reverse Harem': ['Otome', 'Bishounen', 'Romance', 'Fantasy', 'School', 'Shoujo'],
  'Love Triangle': ['Romance', 'Drama', 'School', 'Heartbreak', 'Coming of Age', 'Youth'],
  'Found Family': ['Wholesome', 'Adoption', 'Friendship', 'Drama', 'Slice of Life', 'Fantasy'],
};

export function getSuggestedTags(category: string): string[] {
  if (!category || !category.trim()) return [];
  const normalized = category.trim().toLowerCase();

  // 1. Exact case-insensitive match
  for (const [key, tags] of Object.entries(RELATED_TAGS_MAP)) {
    if (key.toLowerCase() === normalized) {
      return tags;
    }
  }

  // 2. Substring / partial match
  for (const [key, tags] of Object.entries(RELATED_TAGS_MAP)) {
    if (normalized.includes(key.toLowerCase()) || key.toLowerCase().includes(normalized)) {
      return tags;
    }
  }

  // 3. Keyword heuristic fallbacks
  if (normalized.includes('vamp') || normalized.includes('blood') || normalized.includes('goth')) {
    return RELATED_TAGS_MAP['Vampires'];
  }
  if (normalized.includes('apoc') || normalized.includes('wasteland') || normalized.includes('zombie')) {
    return RELATED_TAGS_MAP['Post-Apocalyptic'];
  }
  if (normalized.includes('magic') || normalized.includes('witch') || normalized.includes('wizard')) {
    return RELATED_TAGS_MAP['Magic'];
  }
  if (normalized.includes('fight') || normalized.includes('battle') || normalized.includes('combat')) {
    return RELATED_TAGS_MAP['Action'];
  }
  if (normalized.includes('love') || normalized.includes('couple') || normalized.includes('date')) {
    return RELATED_TAGS_MAP['Romance'];
  }
  if (normalized.includes('future') || normalized.includes('tech') || normalized.includes('robot')) {
    return RELATED_TAGS_MAP['Sci-Fi'];
  }

  // 4. Default broad tropes
  return ['Supernatural', 'Action', 'Drama', 'Fantasy', 'Adventure', 'Mystery'];
}

const DEFAULT_DISCOVER_RAILS: DiscoverRailItem[] = [
  { id: 'trending', title: 'Trending Now', type: 'builtin', icon: 'flame', enabled: true, limit: 15 },
  { id: 'seasonal', title: 'Popular This Season', type: 'builtin', icon: 'calendar', enabled: true, limit: 15 },
  { id: 'top_rated', title: 'All-Time Masterpieces', type: 'builtin', icon: 'trophy', enabled: true, limit: 20 },
  { id: 'action', title: 'Top Action & Adventure', type: 'genre', genre: 'Action', icon: 'swords', enabled: true, limit: 20 },
  { id: 'romance', title: 'Romance & Drama Hits', type: 'genre', genre: 'Romance', icon: 'heart', enabled: true, limit: 20 },
  { id: 'slice_of_life', title: 'Slice of Life & Relaxing', type: 'genre', genre: 'Slice of Life', icon: 'coffee', enabled: true, limit: 20 },
  { id: 'psychological', title: 'Psychological & Mind Games', type: 'genre', genre: 'Psychological', icon: 'brain', enabled: true, limit: 20 },
  { id: 'sci_fi', title: 'Sci-Fi & Cyberpunk', type: 'genre', genre: 'Sci-Fi', icon: 'rocket', enabled: true, limit: 20 },
];

export interface GenreCategoryGroup {
  name: string;
  items: string[];
}

export const ANIME_GENRE_GROUPS: GenreCategoryGroup[] = [
  {
    name: 'Popular Tropes & Themes',
    items: [
      'Isekai',
      'Time Travel',
      'Cyberpunk',
      'Post-Apocalyptic',
      'Super Power',
      'Magic',
      'Urban Fantasy',
      'Swordplay',
      'Martial Arts',
      'Military',
      'Historical',
      'Survival',
      'Demons',
      'Vampire',
      'Vampires',
      'Gore',
      'Space',
      'Mythology',
      'Revenge',
      'Crime',
      'Detective',
      'Anti-Hero',
      'Video Games',
      'Dystopian',
    ],
  },
  {
    name: 'Core Story Genres',
    items: [
      'Action',
      'Adventure',
      'Comedy',
      'Drama',
      'Ecchi',
      'Fantasy',
      'Horror',
      'Mahou Shoujo',
      'Mecha',
      'Music',
      'Mystery',
      'Psychological',
      'Romance',
      'Sci-Fi',
      'Slice of Life',
      'Sports',
      'Supernatural',
      'Thriller',
      'Tragedy',
    ],
  },
  {
    name: 'Demographics & Target Audience',
    items: [
      'Shounen',
      'Seinen',
      'Shoujo',
      'Josei',
      'Kids',
      'Coming of Age',
    ],
  },
  {
    name: 'Setting & Lifestyle',
    items: [
      'School',
      'Workplace',
      'College',
      'Idols',
      'Athletics',
      'Gourmet',
      'Otaku Culture',
      'Travel',
      'Iyashikei',
    ],
  },
  {
    name: 'Romance & Relationships',
    items: [
      'Rom-Com',
      'Harem',
      'Reverse Harem',
      'Love Triangle',
      'Found Family',
    ],
  },
];

export const ALL_ANIME_GENRES = Array.from(
  new Set(ANIME_GENRE_GROUPS.flatMap((g) => g.items))
).sort();

interface DiscoverCustomizerPageProps {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onNavigate?: (tab: string) => void;
}

export const DiscoverCustomizerPage: React.FC<DiscoverCustomizerPageProps> = ({
  onToast,
  onNavigate,
}) => {
  const qc = useQueryClient();
  const confirm = useConfirm();
  const [addRailOpen, setAddRailOpen] = useState(false);
  const [newRailTitle, setNewRailTitle] = useState('Top Isekai & Reincarnation Hits');
  const [newRailGenre, setNewRailGenre] = useState('Isekai');
  const [isCustomGenre, setIsCustomGenre] = useState(false);
  const [customGenreText, setCustomGenreText] = useState('');
  const [newRailTags, setNewRailTags] = useState<string[]>(() => getSuggestedTags('Isekai').slice(0, 3));
  const [customTagInput, setCustomTagInput] = useState('');
  const [newRailUnlimited, setNewRailUnlimited] = useState(true);
  const [newRailLimit, setNewRailLimit] = useState(25);
  const [newRailIcon, setNewRailIcon] = useState('portal');

  const finalGenre = isCustomGenre ? customGenreText.trim() : newRailGenre.trim();

  const suggestedList = useMemo(() => {
    return getSuggestedTags(finalGenre);
  }, [finalGenre]);

  const previewQuery = useQuery({
    queryKey: ['rail-db-preview', finalGenre, newRailTags.join(',')],
    queryFn: () => adminApi.previewRail({ genre: finalGenre, tags: newRailTags.join(','), limit: 5 }),
    enabled: addRailOpen && Boolean(finalGenre || newRailTags.length > 0),
    staleTime: 3_000,
  });

  const settingsQuery = useQuery({
    queryKey: ['admin-settings'],
    queryFn: adminApi.listSettings,
  });

  const updateSettingMut = useMutation({
    mutationFn: ({ key, value }: { key: string; value: unknown; label?: string }) =>
      adminApi.updateSetting(key, value),
    onSuccess: (_, variables) => {
      qc.invalidateQueries({ queryKey: ['admin-settings'] });
      const label = (variables as { label?: string })?.label || 'Discover shelf layout saved';
      onToast(label, 'ok');
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Failed to update setting');
      onToast(msg, 'err');
    },
  });

  const railsConfigSetting = settingsQuery.data?.find((s) => s.key === 'discover_rails_config');
  const activeRails: DiscoverRailItem[] = Array.isArray(railsConfigSetting?.value)
    ? (railsConfigSetting.value as DiscoverRailItem[])
    : DEFAULT_DISCOVER_RAILS;

  const saveRails = (updatedRails: DiscoverRailItem[], label = 'Shelf layout saved') => {
    updateSettingMut.mutate({
      key: 'discover_rails_config',
      value: updatedRails,
      label,
    });
  };

  const handleToggleRail = (index: number) => {
    const updated = activeRails.map((r, i) => (i === index ? { ...r, enabled: !r.enabled } : r));
    saveRails(updated, 'Shelf visibility updated');
  };

  const handleMoveRail = (index: number, direction: 'up' | 'down') => {
    const targetIdx = direction === 'up' ? index - 1 : index + 1;
    if (targetIdx < 0 || targetIdx >= activeRails.length) return;
    const updated = [...activeRails];
    const [moved] = updated.splice(index, 1);
    updated.splice(targetIdx, 0, moved);
    saveRails(updated, 'Shelf order updated');
  };

  const handleLimitChange = (index: number, newLimitVal: number) => {
    const updated = activeRails.map((r, i) => {
      if (i === index) {
        if (newLimitVal <= 0) {
          return { ...r, limit: 0, unlimited: true };
        }
        return { ...r, limit: newLimitVal, unlimited: false };
      }
      return r;
    });
    saveRails(updated, 'Shelf limit updated');
  };

  const handleDeleteRail = async (index: number) => {
    const rail = activeRails[index];
    const ok = await confirm({
      title: 'Delete Discover Rail?',
      message: `Remove the "${rail?.title || 'custom'}" shelf from the Discover configuration?`,
      confirmLabel: 'Remove Shelf',
      variant: 'danger',
    });
    if (!ok) return;
    const updated = activeRails.filter((_, i) => i !== index);
    saveRails(updated, 'Shelf removed');
  };

  const handleToggleTag = (tag: string) => {
    setNewRailTags((prev) =>
      prev.includes(tag) ? prev.filter((t) => t !== tag) : [...prev, tag]
    );
  };

  const handleAddCustomTag = () => {
    const trimmed = customTagInput.trim();
    if (trimmed && !newRailTags.includes(trimmed)) {
      setNewRailTags((prev) => [...prev, trimmed]);
      setCustomTagInput('');
    }
  };

  const handleSelectGenre = (val: string) => {
    setNewRailGenre(val);
    if (!newRailTitle || newRailTitle.endsWith('Hits & Highlights') || newRailTitle.includes('Hits') || newRailTitle.includes('Top')) {
      if (val === 'Isekai') {
        setNewRailTitle('Top Isekai & Reincarnation Hits');
      } else if (val === 'Cyberpunk') {
        setNewRailTitle('Cyberpunk & High-Tech Dystopias');
      } else if (val === 'Shounen') {
        setNewRailTitle('Shounen Powerhouses & Tournaments');
      } else if (val === 'Post-Apocalyptic') {
        setNewRailTitle('Post-Apocalyptic Survival & Wastelands');
      } else if (val === 'Vampires' || val === 'Vampire') {
        setNewRailTitle('Vampire & Gothic Dark Legends');
      } else if (val === 'Demons') {
        setNewRailTitle('Demons & Exorcism Battles');
      } else if (val === 'Time Travel') {
        setNewRailTitle('Time Travel & Paradox Thrillers');
      } else {
        setNewRailTitle(`${val} Hits & Highlights`);
      }
    }
    // Dynamically auto-populate tags with the new category's top suggestions
    const suggestions = getSuggestedTags(val);
    setNewRailTags(suggestions.slice(0, 3));
  };

  const handleCustomGenreChange = (v: string) => {
    setCustomGenreText(v);
    if (!newRailTitle || newRailTitle.endsWith('Hits & Highlights')) {
      setNewRailTitle(v ? `${v} Hits & Highlights` : '');
    }
    if (v.trim()) {
      const suggestions = getSuggestedTags(v.trim());
      setNewRailTags(suggestions.slice(0, 3));
    }
  };

  const handleAddCustomRail = (e: React.FormEvent) => {
    e.preventDefault();
    if (!newRailTitle.trim() || (!finalGenre && newRailTags.length === 0)) return;
    const slug = (finalGenre || newRailTags[0] || 'custom')
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, '_') + '_' + Date.now().toString().slice(-4);
    const newRail: DiscoverRailItem = {
      id: slug,
      title: newRailTitle.trim(),
      type: 'genre',
      genre: finalGenre || undefined,
      tags: newRailTags.length > 0 ? newRailTags : undefined,
      enabled: true,
      unlimited: newRailUnlimited,
      limit: newRailUnlimited ? 0 : (Number(newRailLimit) || 20),
      icon: newRailIcon || 'portal',
    };
    saveRails([...activeRails, newRail], `Added "${newRail.title}" shelf`);
    setNewRailTitle('Top Isekai & Reincarnation Hits');
    setCustomGenreText('');
    setIsCustomGenre(false);
    setNewRailTags(getSuggestedTags('Isekai').slice(0, 3));
    setAddRailOpen(false);
  };

  const sectionSwitches = [
    { key: 'section_genre_rails_enabled', label: 'Category & Genre Shelves', hint: 'Horizontal scrollable genre rails on client home screen' },
    { key: 'section_hero_slideshow_enabled', label: 'Hero Slideshow Carousel', hint: 'Top banner carousel for featured titles' },
    { key: 'section_podium_enabled', label: 'Hall of Fame Top 3 Podium', hint: 'Gold, Silver & Bronze spotlight podium' },
    { key: 'section_recommendations_rail_enabled', label: 'Adaptive Recommendations', hint: 'Personalized AI/user taste recommendations' },
    { key: 'section_schedule_bar_enabled', label: 'Airing Schedule Shortcut Bar', hint: 'Quick today/weekly broadcast schedule pill' },
  ];

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight">Discover Rails &amp; Category Shelves Customizer</h2>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Control the layout of the mobile &amp; web Discover screen: reorder rails, set limits, toggle sections, and add custom genre shelves.
          </p>
        </div>

        {onNavigate && (
          <button
            type="button"
            onClick={() => onNavigate('curations')}
            className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 text-xs font-semibold hover:bg-slate-50 dark:hover:bg-white/5 transition shrink-0"
          >
            <IconSpotlights className="h-3.5 w-3.5 text-orange-500" />
            <span>Manage Hero &amp; Podium Pins</span>
          </button>
        )}
      </div>

      {/* Surface Master Switches */}
      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
        <div>
          <h3 className="text-sm font-semibold flex items-center gap-2">
            <IconLayers className="h-4 w-4 text-orange-500" />
            Discover Surface Master Switches
          </h3>
          <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
            Toggle entire components and shelves active or inactive on the client app home screen in real-time.
          </p>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
          {sectionSwitches.map((item) => {
            const setting = settingsQuery.data?.find((s) => s.key === item.key);
            const isEnabled = typeof setting?.value === 'boolean' ? setting.value : true;
            return (
              <div
                key={item.key}
                className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]"
              >
                <div className="min-w-0">
                  <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 truncate">
                    {item.label}
                  </div>
                  <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 line-clamp-1">
                    {item.hint}
                  </div>
                </div>
                <button
                  type="button"
                  role="switch"
                  aria-checked={isEnabled}
                  aria-label={`Toggle ${item.label}`}
                  onClick={() =>
                    updateSettingMut.mutate({
                      key: item.key,
                      value: !isEnabled,
                      label: `${item.label} ${!isEnabled ? 'enabled' : 'disabled'}`,
                    })
                  }
                  disabled={updateSettingMut.isPending}
                  className={`relative inline-flex h-5 w-9 shrink-0 cursor-pointer rounded-full border-2 border-transparent transition-colors ${
                    isEnabled ? 'bg-orange-600' : 'bg-slate-300 dark:bg-white/15'
                  }`}
                >
                  <span
                    className={`inline-block h-4 w-4 transform rounded-full bg-white shadow transition ${
                      isEnabled ? 'translate-x-4' : 'translate-x-0'
                    }`}
                  />
                </button>
              </div>
            );
          })}
        </div>
      </div>

      {/* Dynamic Rails Order & Limit Controller */}
      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div>
            <h3 className="text-sm font-semibold flex items-center gap-2">
              <IconSliders className="h-4 w-4 text-orange-500" />
              Category Rails Order, Limits &amp; Visibility
            </h3>
            <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
              Change the sequence of rails, adjust item counts per rail, or add new genre categories.
            </p>
          </div>

          <button
            type="button"
            onClick={() => setAddRailOpen((prev) => !prev)}
            className="inline-flex items-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white px-3 py-1.5 text-xs font-semibold shadow-xs transition"
          >
            <IconPlus className="h-3.5 w-3.5" />
            <span>Add Custom Genre Rail</span>
          </button>
        </div>

        {/* Add Custom Rail Form */}
        {addRailOpen && (
          <form
            onSubmit={handleAddCustomRail}
            className="rounded-xl border border-orange-500/30 bg-orange-500/[0.04] p-4 space-y-4"
          >
            <div className="flex items-center justify-between">
              <div className="text-xs font-semibold text-orange-600 dark:text-orange-400 flex items-center gap-1.5">
                <IconSliders className="h-4 w-4" />
                <span>Configure &amp; Add Discover Category Shelf</span>
              </div>
              <span className="text-[10px] text-slate-500 dark:text-slate-400">
                Union multi-tag matching prevents empty shelves
              </span>
            </div>

            {/* Top row: Primary Genre, Title & Limit */}
            <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
              <div>
                <div className="flex items-center justify-between mb-1">
                  <label className="block text-[11px] font-medium text-slate-600 dark:text-slate-400">
                    Primary Genre / Category
                  </label>
                  <button
                    type="button"
                    onClick={() => {
                      setIsCustomGenre((c) => !c);
                      if (!isCustomGenre) {
                        setCustomGenreText('');
                      }
                    }}
                    className="text-[10px] text-orange-600 dark:text-orange-400 hover:underline font-semibold cursor-pointer"
                  >
                    {isCustomGenre ? 'Choose from list' : '+ Custom Genre'}
                  </button>
                </div>

                {isCustomGenre ? (
                  <input
                    aria-label="Custom genre or keyword tag"
                    value={customGenreText}
                    onChange={(e) => handleCustomGenreChange(e.target.value)}
                    placeholder="e.g. Isekai, Samurai, Cyberpunk, Post-Apocalyptic..."
                    required
                    autoFocus
                    className="w-full rounded-lg border border-orange-500 bg-white dark:bg-[#141b29] px-2.5 py-1.5 text-xs outline-none focus:ring-1 focus:ring-orange-500 font-medium"
                  />
                ) : (
                  <CustomSelect
                    value={newRailGenre}
                    onChange={handleSelectGenre}
                    groups={ANIME_GENRE_GROUPS.map((g) => ({
                      name: g.name,
                      items: g.items.map((item) => ({ value: item, label: item })),
                    }))}
                    searchable
                    placement="auto"
                    size="sm"
                    className="w-full"
                    customAction={{
                      label: '+ Custom Keyword / Tag...',
                      onClick: () => {
                        setIsCustomGenre(true);
                        setCustomGenreText('');
                      },
                    }}
                  />
                )}
              </div>

              <div>
                <label htmlFor="discover-shelf-title" className="block text-[11px] font-medium text-slate-600 dark:text-slate-400 mb-1">
                  Shelf Display Title
                </label>
                <input
                  id="discover-shelf-title"
                  value={newRailTitle}
                  onChange={(e) => setNewRailTitle(e.target.value)}
                  placeholder="e.g. Top Isekai & Reincarnation Hits"
                  required
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-2.5 py-1.5 text-xs outline-none focus:border-orange-500"
                />
              </div>

              <div>
                  <div className="flex items-center justify-between mb-1">
                    <label htmlFor="discover-shelf-limit" className="block text-[11px] font-medium text-slate-600 dark:text-slate-400">
                      Shelf Limit Strategy
                    </label>
                    <button
                      type="button"
                      role="switch"
                      aria-checked={newRailUnlimited}
                      onClick={() => setNewRailUnlimited((prev) => !prev)}
                      className="flex items-center gap-2 cursor-pointer text-[10px] font-semibold text-orange-600 dark:text-orange-400"
                    >
                      <span
                        className={`relative inline-flex h-4 w-7 shrink-0 rounded-full border-2 border-transparent transition-colors ${
                          newRailUnlimited ? 'bg-orange-600' : 'bg-slate-300 dark:bg-white/15'
                        }`}
                      >
                        <span
                          className={`inline-block h-3 w-3 transform rounded-full bg-white shadow transition ${
                            newRailUnlimited ? 'translate-x-3' : 'translate-x-0'
                          }`}
                        />
                      </span>
                      <span>Unlimited (DB + Online)</span>
                    </button>
                  </div>
                  {newRailUnlimited ? (
                    <div className="flex items-center justify-center gap-2 rounded-lg border border-emerald-500/20 bg-emerald-500/10 px-2.5 py-1.5 text-xs font-medium text-emerald-600 dark:text-emerald-400">
                      <IconDatabase className="h-3.5 w-3.5" />
                      <span>All Matches · Local DB + Online Sources</span>
                    </div>
                  ) : (
                  <input
                    id="discover-shelf-limit"
                    type="number"
                    min={1}
                    max={500}
                    value={newRailLimit}
                    onChange={(e) => setNewRailLimit(Number(e.target.value))}
                    placeholder="e.g. 25"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-2.5 py-1.5 text-xs outline-none focus:border-orange-500 font-mono"
                  />
                )}
              </div>
            </div>

            {/* Shelf Icon Selection (24 Custom Minimalist Icons) */}
            <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-white/70 dark:bg-[#141b29]/70 p-3 space-y-2">
              <div className="flex items-center justify-between">
                <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-1.5">
                  <IconSliders className="h-3.5 w-3.5 text-orange-500" />
                  <span>Shelf Icon Selection</span>
                  <span className="text-[10px] font-normal text-slate-500 dark:text-slate-400">
                    (24 custom minimalist vector icons)
                  </span>
                </div>
                <span className="text-[11px] font-mono font-semibold text-orange-600 dark:text-orange-400 bg-orange-500/10 px-2 py-0.5 rounded border border-orange-500/20">
                  Selected: {RAIL_ICON_OPTIONS.find((o) => o.id === newRailIcon)?.label || newRailIcon}
                </span>
              </div>

              <div className="grid grid-cols-4 sm:grid-cols-6 md:grid-cols-8 gap-1.5 max-h-40 overflow-y-auto p-1.5 rounded-lg border border-slate-200/60 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.01]">
                {RAIL_ICON_OPTIONS.map((opt) => {
                  const IconComp = opt.icon;
                  const isSelected = newRailIcon === opt.id;
                  return (
                    <button
                      key={opt.id}
                      type="button"
                      onClick={() => setNewRailIcon(opt.id)}
                      title={opt.label}
                      className={`flex flex-col items-center justify-center p-2 rounded-lg border transition cursor-pointer text-center ${
                        isSelected
                          ? 'border-orange-500 bg-orange-500/15 text-orange-600 dark:text-orange-400 shadow-xs'
                          : 'border-transparent text-slate-500 hover:text-slate-900 dark:hover:text-white hover:bg-slate-100 dark:hover:bg-white/5'
                      }`}
                    >
                      <IconComp className="w-5 h-5 mb-1 shrink-0" />
                      <span className="text-[9px] font-medium truncate w-full leading-tight">
                        {opt.label.split(' ')[0]}
                      </span>
                    </button>
                  );
                })}
              </div>
            </div>

            {/* Related Tags & Tropes Selector (Prevent Empty Shelves) */}
            <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-white/70 dark:bg-[#141b29]/70 p-3 space-y-2.5">
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2">
                <div>
                  <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-1.5">
                    <span>Related Tags &amp; Tropes</span>
                    <span className="text-[10px] font-normal text-slate-500 dark:text-slate-400">
                      (Anime matching either the genre OR any of these tags will be included)
                    </span>
                  </div>
                </div>

                {/* Custom Tag Input */}
                <div className="flex items-center gap-1.5">
                  <input
                    aria-label="Add custom related tag"
                    value={customTagInput}
                    onChange={(e) => setCustomTagInput(e.target.value)}
                    onKeyDown={(e) => {
                      if (e.key === 'Enter') {
                        // Prevent premature submission during IME character composition (Japanese/Chinese/Korean)
                        if (e.nativeEvent.isComposing || e.keyCode === 229) return;
                        e.preventDefault();
                        handleAddCustomTag();
                      }
                    }}
                    placeholder="Add custom tag (e.g. Demons)..."
                    className="rounded-md border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-2 py-1 text-xs outline-none focus:border-orange-500 w-44"
                  />
                  <button
                    type="button"
                    onClick={handleAddCustomTag}
                    className="px-2.5 py-1 rounded-md bg-slate-100 dark:bg-white/10 hover:bg-orange-500 hover:text-white text-xs font-semibold transition cursor-pointer"
                  >
                    + Add
                  </button>
                </div>
              </div>

              {/* Active Selected Tags */}
              <div className="flex flex-wrap items-center gap-1.5 min-h-[28px]">
                <span className="text-[11px] text-slate-400 font-medium mr-1">Active:</span>
                {newRailTags.length === 0 ? (
                  <span className="text-[11px] text-slate-400 italic">No additional tags selected (genre only)</span>
                ) : (
                  newRailTags.map((tag) => (
                    <span
                      key={tag}
                      className="inline-flex items-center gap-1 rounded-full bg-orange-500/15 border border-orange-500/30 text-orange-600 dark:text-orange-400 px-2 py-0.5 text-xs font-medium"
                    >
                      <span>{tag}</span>
                      <button
                        type="button"
                        aria-label={`Remove tag ${tag}`}
                        onClick={() => handleToggleTag(tag)}
                        className="hover:text-rose-500 cursor-pointer p-0.5"
                      >
                        <IconX className="h-2.5 w-2.5" />
                      </button>
                    </span>
                  ))
                )}
              </div>

              {/* Suggested Tags from Comprehensive Dictionary */}
              {suggestedList.length > 0 && (
                <div className="flex flex-wrap items-center gap-1.5 pt-1 border-t border-slate-100 dark:border-white/5">
                  <span className="text-[10px] uppercase tracking-wider font-semibold text-slate-400 mr-1">
                    Suggested for {finalGenre || 'this category'}:
                  </span>
                  {suggestedList.map((tag) => {
                    const isSelected = newRailTags.includes(tag);
                    return (
                      <button
                        key={tag}
                        type="button"
                        onClick={() => handleToggleTag(tag)}
                        className={`inline-flex items-center gap-1 rounded-md px-2 py-0.5 text-[11px] font-medium transition cursor-pointer ${
                          isSelected
                            ? 'bg-orange-600 text-white shadow-xs'
                            : 'bg-slate-100 dark:bg-white/5 hover:bg-slate-200 dark:hover:bg-white/10 text-slate-600 dark:text-slate-300'
                        }`}
                      >
                        {isSelected ? <IconCheckCircle className="h-2.5 w-2.5" /> : '+'}
                        <span>{tag}</span>
                      </button>
                    );
                  })}
                </div>
              )}
            </div>

            {/* Live Database Matching & Live Mini Poster Preview */}
            <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-white/70 dark:bg-[#141b29]/70 p-3 space-y-2.5">
              <div className="flex items-center justify-between">
                <div className="flex items-center gap-2">
                  <IconDatabase className="h-4 w-4 text-orange-500" />
                  <span className="text-xs font-semibold text-slate-700 dark:text-slate-300">
                    Live Database Matches:
                  </span>
                  {previewQuery.isLoading ? (
                    <span className="text-xs text-slate-400 animate-pulse">
                      Calculating matching anime in local DB...
                    </span>
                  ) : previewQuery.isError ? (
                    <span className="text-xs text-rose-500">
                      Failed to fetch match count
                    </span>
                  ) : (
                    <span
                      className={`inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-xs font-bold border ${
                        (previewQuery.data?.total ?? 0) > 0
                          ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 border-emerald-500/20'
                          : 'bg-amber-500/15 text-amber-600 dark:text-amber-400 border-amber-500/20'
                      }`}
                    >
                      {(previewQuery.data?.total ?? 0) > 0 ? (
                        <IconCheckCircle className="h-3 w-3" />
                      ) : (
                        <IconAlertTriangle className="h-3 w-3" />
                      )}
                      <span>{previewQuery.data?.total ?? 0} titles matched (DB + Online)</span>
                    </span>
                  )}
                </div>

                <div className="flex items-center gap-2">
                  {onNavigate && (previewQuery.data?.total ?? 0) < 5 && !previewQuery.isLoading && (
                    <button
                      type="button"
                      onClick={() => onNavigate('sync')}
                      className="inline-flex items-center gap-1 px-2.5 py-1 rounded-md text-[11px] font-medium border border-orange-500/30 text-orange-600 dark:text-orange-400 bg-orange-500/5 hover:bg-orange-500/15 transition cursor-pointer"
                      title="Sync anime catalog from AniList to populate more titles"
                    >
                      <IconSync className="h-3 w-3" />
                      <span>Sync AniList Titles</span>
                    </button>
                  )}
                  {newRailUnlimited && (
                    <span className="text-[10px] font-mono font-medium text-emerald-600 dark:text-emerald-400 bg-emerald-500/10 px-2 py-0.5 rounded border border-emerald-500/20">
                      Unlimited: DB + Online Sources
                    </span>
                  )}
                </div>
              </div>

              {/* Mini Poster Preview Strip */}
              <div className="pt-2 border-t border-slate-100 dark:border-white/5">
                <div className="text-[10px] uppercase tracking-wider font-semibold text-slate-400 mb-2">
                  Sample Titles for this Shelf (DB + Online Preview):
                </div>
                {previewQuery.isLoading ? (
                  <div className="flex items-center gap-2">
                    {[1, 2, 3, 4, 5].map((idx) => (
                      <div
                        key={idx}
                        className="w-14 h-20 rounded bg-slate-200 dark:bg-white/5 animate-pulse shrink-0"
                      />
                    ))}
                  </div>
                ) : (previewQuery.data?.items ?? []).length > 0 ? (
                  <div className="flex items-center gap-3 overflow-x-auto pb-1">
                    {previewQuery.data!.items.slice(0, 6).map((anime) => (
                      <div
                        key={anime.id}
                        className="flex flex-col items-center w-16 shrink-0 group relative"
                        title={anime.title_english || anime.title_romaji}
                      >
                        <div className="w-16 h-22 rounded-md overflow-hidden bg-slate-200 dark:bg-white/10 shadow-xs relative border border-slate-200 dark:border-white/10">
                          {anime.cover_image_large ? (
                            <img
                              src={resolveMediaUrl(anime.cover_image_large)}
                              alt={anime.title_romaji}
                              className="w-full h-full object-cover group-hover:scale-105 transition-transform duration-200"
                              loading="lazy"
                            />
                          ) : (
                            <div className="w-full h-full flex items-center justify-center text-[9px] text-slate-400 text-center p-1 font-mono">
                              No Cover
                            </div>
                          )}
                          {anime.avg_score && (
                            <span className="absolute bottom-1 right-1 px-1 py-0.5 rounded bg-black/75 text-[9px] font-bold text-white font-mono leading-none">
                              {anime.avg_score}
                            </span>
                          )}
                        </div>
                        <span className="text-[10px] font-medium text-slate-700 dark:text-slate-300 truncate w-full text-center mt-1">
                          {anime.title_english || anime.title_romaji}
                        </span>
                      </div>
                    ))}
                  </div>
                ) : (
                  <div className="flex items-center gap-2 py-3 px-3 rounded-lg border border-amber-500/20 bg-amber-500/5 text-amber-700 dark:text-amber-300 text-xs">
                    <IconSearchOff className="h-4 w-4 shrink-0 text-amber-500" />
                    <span>
                      No anime in local database currently match this genre + tag combination. Select additional related tags above to broaden the match.
                    </span>
                  </div>
                )}
              </div>
            </div>

            {/* Form actions */}
            <div className="flex items-center justify-end gap-2 pt-1">
              <button
                type="button"
                onClick={() => setAddRailOpen(false)}
                className="px-3.5 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 text-xs text-slate-600 dark:text-slate-400 hover:bg-slate-100 dark:hover:bg-white/5 cursor-pointer"
              >
                Cancel
              </button>
              <button
                type="submit"
                className="px-4 py-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white text-xs font-semibold shadow-xs transition cursor-pointer"
              >
                Add Category Shelf
              </button>
            </div>
          </form>
        )}

        {/* Rails Table */}
        <div tabIndex={0} role="region" aria-label="Discover customizer rails table" className="overflow-x-auto rounded-xl border border-slate-200 dark:border-white/10 focus:outline-none focus:ring-1 focus:ring-orange-500/50">
          <table className="w-full text-left border-collapse text-xs">
            <thead>
              <tr className="border-b border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                <th className="px-4 py-2.5 w-16 text-center">Order</th>
                <th className="px-4 py-2.5 w-16 text-center">Status</th>
                <th className="px-4 py-2.5">Rail Name</th>
                <th className="px-4 py-2.5 w-44 min-w-[150px]">Type</th>
                <th className="px-4 py-2.5 w-36 text-center">Unlimited Scrolling</th>
                <th className="px-4 py-2.5 w-36">Limit</th>
                <th className="px-4 py-2.5 w-20 text-right">Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100 dark:divide-white/5">
              {activeRails.map((rail, index) => (
                <tr
                  key={rail.id}
                  className={`hover:bg-slate-50 dark:hover:bg-white/[0.02] transition ${
                    !rail.enabled ? 'opacity-50' : ''
                  }`}
                >
                  {/* Order Buttons */}
                  <td className="px-4 py-2 text-center">
                    <div className="inline-flex items-center gap-1">
                      <Tooltip content="Move Up" side="top">
                        <button
                          type="button"
                          aria-label={`Move shelf ${rail.title} up`}
                          disabled={index === 0}
                          onClick={() => handleMoveRail(index, 'up')}
                          className="p-1 rounded hover:bg-slate-200 dark:hover:bg-white/10 disabled:opacity-30 transition cursor-pointer"
                        >
                          <IconArrowUp className="h-3.5 w-3.5" />
                        </button>
                      </Tooltip>
                      <Tooltip content="Move Down" side="top">
                        <button
                          type="button"
                          aria-label={`Move shelf ${rail.title} down`}
                          disabled={index === activeRails.length - 1}
                          onClick={() => handleMoveRail(index, 'down')}
                          className="p-1 rounded hover:bg-slate-200 dark:hover:bg-white/10 disabled:opacity-30 transition cursor-pointer"
                        >
                          <IconArrowDown className="h-3.5 w-3.5" />
                        </button>
                      </Tooltip>
                    </div>
                  </td>

                  {/* Enabled Toggle */}
                  <td className="px-4 py-2 text-center">
                    <button
                      type="button"
                      role="switch"
                      aria-checked={rail.enabled}
                      aria-label={`Enable or disable shelf ${rail.title}`}
                      onClick={() => handleToggleRail(index)}
                      className={`relative inline-flex h-5 w-9 shrink-0 cursor-pointer rounded-full border-2 border-transparent transition-colors ${
                        rail.enabled ? 'bg-orange-600' : 'bg-slate-300 dark:bg-white/15'
                      }`}
                    >
                      <span
                        className={`inline-block h-4 w-4 transform rounded-full bg-white shadow transition ${
                          rail.enabled ? 'translate-x-4' : 'translate-x-0'
                        }`}
                      />
                    </button>
                  </td>

                  {/* Rail Title */}
                  <td className="px-4 py-2">
                    <div className="font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-2">
                      {(() => {
                        const IconComp = resolveRailIconComponent(rail.icon, rail.id);
                        return <IconComp className="w-4 h-4 text-orange-500 shrink-0" />;
                      })()}
                      <span>{rail.title}</span>
                    </div>
                    <div className="text-[10px] font-mono text-slate-400">{rail.id}</div>
                    {rail.tags && rail.tags.length > 0 && (
                      <div className="flex flex-wrap items-center gap-1 mt-1">
                        {rail.tags.map((t) => (
                          <span
                            key={t}
                            className="inline-flex items-center px-1.5 py-0.5 rounded text-[9px] font-medium bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20 font-mono"
                          >
                            +{t}
                          </span>
                        ))}
                      </div>
                    )}
                  </td>

                  {/* Type Pill */}
                  <td className="px-4 py-2 whitespace-nowrap">
                    <div className="flex flex-col items-start gap-1">
                      <span
                        className={`inline-flex items-center whitespace-nowrap rounded px-2.5 py-1 font-mono text-[10px] uppercase font-semibold ${
                          rail.type === 'builtin'
                            ? 'bg-sky-500/15 text-sky-600 dark:text-sky-400'
                            : rail.type === 'genre'
                            ? 'bg-orange-500/15 text-orange-600 dark:text-orange-400'
                            : 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400'
                        }`}
                      >
                        {rail.genre ? `Genre: ${rail.genre}` : rail.type}
                      </span>
                      {rail.tags && rail.tags.length > 0 && (
                        <span className="text-[9px] text-slate-400 font-mono">
                          +{rail.tags.length} related tags
                        </span>
                      )}
                    </div>
                  </td>

                  {/* Unlimited Scrolling (DB + Online Sources) Toggle Switch */}
                  <td className="px-4 py-2 text-center">
                    <Tooltip
                      content={
                        rail.limit <= 0 || rail.unlimited
                          ? 'Unlimited Scrolling ON (fetches Local DB + Online Sources)'
                          : 'Turn on Unlimited Scrolling (DB + Online Sources)'
                      }
                      side="top"
                    >
                      <button
                        type="button"
                        role="switch"
                        aria-checked={rail.limit <= 0 || Boolean(rail.unlimited)}
                        aria-label={`Toggle unlimited scrolling for shelf ${rail.title}`}
                        onClick={() => handleLimitChange(index, rail.limit <= 0 || rail.unlimited ? 20 : 0)}
                        className={`relative inline-flex h-5 w-9 shrink-0 cursor-pointer rounded-full border-2 border-transparent transition-colors ${
                          rail.limit <= 0 || rail.unlimited ? 'bg-emerald-600' : 'bg-slate-300 dark:bg-white/15'
                        }`}
                      >
                        <span
                          className={`inline-block h-4 w-4 transform rounded-full bg-white shadow transition ${
                            rail.limit <= 0 || rail.unlimited ? 'translate-x-4' : 'translate-x-0'
                          }`}
                        />
                      </button>
                    </Tooltip>
                  </td>

                  {/* Limit Input / Unlimited Pill */}
                  <td className="px-4 py-2">
                    {rail.limit <= 0 || rail.unlimited ? (
                      <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded bg-emerald-500/15 text-emerald-600 dark:text-emerald-400 font-mono text-[10px] font-semibold border border-emerald-500/20">
                        <IconDatabase className="h-3 w-3" />
                        Unlimited (DB + Online)
                      </span>
                    ) : (
                      <div className="inline-flex items-center gap-1.5">
                        <input
                          type="number"
                          aria-label={`Title limit for shelf ${rail.title || rail.id}`}
                          min={1}
                          max={500}
                          value={rail.limit}
                          onChange={(e) => handleLimitChange(index, Number(e.target.value))}
                          className="w-16 rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2 py-1 text-xs font-mono outline-none focus:border-orange-500 text-center"
                        />
                        <span className="text-[10px] text-slate-400">titles</span>
                      </div>
                    )}
                  </td>

                  {/* Delete Action (only for non-builtin or custom) */}
                  <td className="px-4 py-2 text-right">
                    {rail.type !== 'builtin' ? (
                      <Tooltip content="Remove Custom Shelf" side="top">
                        <button
                          type="button"
                          aria-label={`Remove shelf ${rail.title}`}
                          onClick={() => handleDeleteRail(index)}
                          className="p-1 rounded text-rose-500 hover:bg-rose-500/10 transition cursor-pointer"
                        >
                          <IconTrash className="h-3.5 w-3.5" />
                        </button>
                      </Tooltip>
                    ) : (
                      <span className="text-[10px] text-slate-400 font-mono">Core</span>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
};
