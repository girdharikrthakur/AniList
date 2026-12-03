import {
  BlockCategory,
  BlockDefinition,
  BlockNode,
  BlockType,
  generateBlockId,
} from '../types/blockEditor';

export const BLOCK_DEFINITIONS: BlockDefinition[] = [
  // --- Text Blocks ---
  {
    type: 'paragraph',
    category: 'text',
    label: 'Paragraph',
    description: 'Clean body text with inline formatting, links, and bold typography.',
    iconName: 'Type',
    defaultContent: '',
    defaultAttributes: {
      align: 'left',
      fontSize: 'base',
      color: null,
    },
  },
  {
    type: 'heading',
    category: 'text',
    label: 'Heading',
    description: 'Structured section headline from H1 through H6.',
    iconName: 'Heading',
    defaultContent: '',
    defaultAttributes: {
      level: 2,
      align: 'left',
    },
  },
  {
    type: 'quote',
    category: 'text',
    label: 'Quote',
    description: 'Editorial pull-quote or citation with accent left border.',
    iconName: 'Quote',
    defaultContent: '',
    defaultAttributes: {
      citation: '',
      accent: 'orange',
    },
  },
  {
    type: 'callout',
    category: 'text',
    label: 'Callout Notice',
    description: 'Highlighted notice banner with status icon and contextual tone.',
    iconName: 'AlertCircle',
    defaultContent: '',
    defaultAttributes: {
      tone: 'info', // 'info' | 'warning' | 'success' | 'alert'
      title: 'Important Note',
    },
  },
  {
    type: 'code_block',
    category: 'text',
    label: 'Code Block',
    description: 'Preformatted code snippet with syntax coloring.',
    iconName: 'Code',
    defaultContent: '',
    defaultAttributes: {
      language: 'typescript',
      showLineNumbers: true,
    },
  },
  {
    type: 'list',
    category: 'text',
    label: 'List',
    description: 'Ordered, unordered, or checklist bullet points.',
    iconName: 'List',
    defaultContent: 'First item\nSecond item\nThird item',
    defaultAttributes: {
      listStyle: 'unordered', // 'unordered' | 'ordered' | 'checklist'
    },
  },
  {
    type: 'spoiler',
    category: 'text',
    label: 'Spoiler Box',
    description: 'Interactive tap-to-reveal container protecting plot twists.',
    iconName: 'EyeOff',
    defaultContent: '',
    defaultAttributes: {
      warning: 'Contains Plot Spoilers - Click to Reveal',
    },
  },
  {
    type: 'table',
    category: 'text',
    label: 'Table',
    description: 'Clean structured tabular data grid with customizable headers.',
    iconName: 'Table',
    defaultContent: '',
    defaultAttributes: {
      rows: 3,
      cols: 3,
      headers: ['Attribute', 'Specification', 'Status'],
      data: [
        ['Episodes', '24 Episodes', 'Completed'],
        ['Studio', 'MAPPA', 'Verified'],
      ],
    },
  },
  {
    type: 'divider',
    category: 'text',
    label: 'Section Divider',
    description: 'Minimalist horizontal break dividing distinct chapters.',
    iconName: 'Minus',
    defaultAttributes: {
      style: 'solid', // 'solid' | 'dashed' | 'dots'
    },
  },

  // --- Media Blocks ---
  {
    type: 'image',
    category: 'media',
    label: 'Single Image',
    description: 'High-res image asset with cloud storage, aspect ratio, and caption.',
    iconName: 'Image',
    defaultAttributes: {
      url: '',
      caption: '',
      alt: '',
      aspect_ratio: '16:9',
      fit: 'cover',
      borderRadius: 'rounded-xl',
      shadow: 'shadow-md',
      alignment: 'center',
    },
  },
  {
    type: 'gallery',
    category: 'media',
    label: 'Image Gallery',
    description: 'Responsive multi-image collage or carousel display.',
    iconName: 'LayoutGrid',
    defaultAttributes: {
      layout: 'grid', // 'grid' | 'masonry' | 'carousel'
      columns: 3,
      images: [],
    },
  },
  {
    type: 'youtube',
    category: 'media',
    label: 'YouTube Embed',
    description: 'Official trailer, PV, or soundtrack player with timestamp start.',
    iconName: 'Youtube',
    defaultAttributes: {
      url: '',
      video_id: '',
      start_seconds: 0,
      aspect_ratio: '16:9',
    },
  },
  {
    type: 'video',
    category: 'media',
    label: 'Direct Video',
    description: 'Self-hosted HTML5 video player with poster image and custom controls.',
    iconName: 'Video',
    defaultAttributes: {
      url: '',
      poster_url: '',
      autoplay: false,
      loop: false,
      muted: true,
      controls: true,
    },
  },
  {
    type: 'audio',
    category: 'media',
    label: 'Audio Player',
    description: 'Theme song or podcast audio stream with playback controls.',
    iconName: 'Music',
    defaultAttributes: {
      url: '',
      title: 'Soundtrack Track',
      artist: 'Original Score',
    },
  },

  // --- Layout Blocks ---
  {
    type: 'section',
    category: 'layout',
    label: 'Section Container',
    description: 'Full-width or constrained container grouping related blocks.',
    iconName: 'Box',
    isContainer: true,
    defaultAttributes: {
      maxWidth: 'full', // 'narrow' | 'default' | 'wide' | 'full'
      padding: 'p-6',
      background: 'transparent',
      borderRadius: 'rounded-2xl',
      border: true,
    },
  },
  {
    type: 'columns',
    category: 'layout',
    label: 'Multi-Columns',
    description: 'Flexible 2, 3, or 4 column layout with configurable width ratios.',
    iconName: 'Columns',
    isContainer: true,
    defaultAttributes: {
      columns_count: 2,
      ratio: '50-50', // '50-50' | '60-40' | '70-30' | '30-70' | '33-33-33' | 'custom'
      gap: 'gap-4',
      responsiveStack: true, // stack on mobile
    },
  },
  {
    type: 'spacer',
    category: 'layout',
    label: 'Vertical Spacer',
    description: 'Adjustable breathing room between content sections.',
    iconName: 'MoveVertical',
    defaultAttributes: {
      heightPx: 32,
    },
  },

  // --- Advanced Blocks ---
  {
    type: 'rating_card',
    category: 'advanced',
    label: 'Rating Scorecard',
    description: 'Multi-axis editorial critique scorecard with numerical rating pills.',
    iconName: 'BarChart2',
    defaultAttributes: {
      title: 'Editorial Verdict',
      scores: {
        Story: 9.0,
        Animation: 9.5,
        Soundtrack: 8.5,
        Characters: 9.0,
      },
    },
  },
  {
    type: 'accordion',
    category: 'advanced',
    label: 'Accordion / FAQ',
    description: 'Interactive expandable Q&A drawer panels.',
    iconName: 'ChevronDown',
    defaultAttributes: {
      items: [
        { title: 'When does the next season release?', content: 'Scheduled for Summer 2027 broadcast.' },
        { title: 'Is this canon to the manga?', content: 'Faithfully adapts chapters 45 through 98.' },
      ],
    },
  },
  {
    type: 'timeline',
    category: 'advanced',
    label: 'Timeline / Chronology',
    description: 'Vertical timeline showcasing release milestones or story arcs.',
    iconName: 'GitCommit',
    defaultAttributes: {
      events: [
        { date: 'Phase 1', title: 'Prologue Arc', description: 'Episodes 1-12 introduction.' },
        { date: 'Phase 2', title: 'Tournament Climax', description: 'Episodes 13-24 grand finals.' },
      ],
    },
  },
  {
    type: 'button',
    category: 'advanced',
    label: 'Call to Action Button',
    description: 'Prominent interactive CTA button directing readers to linked resources.',
    iconName: 'MousePointer',
    defaultContent: 'Explore Full Franchise',
    defaultAttributes: {
      url: 'https://anitrack.com',
      variant: 'primary', // 'primary' | 'secondary' | 'outline'
      align: 'center',
    },
  },
];

export const BLOCK_DEFINITIONS_BY_TYPE = new Map<BlockType, BlockDefinition>(
  BLOCK_DEFINITIONS.map((def) => [def.type, def])
);

export function getBlockDefinition(type: BlockType): BlockDefinition {
  return (
    BLOCK_DEFINITIONS_BY_TYPE.get(type) || {
      type,
      label: type.replace('_', ' '),
      description: '',
      category: 'text',
      iconName: 'Type',
    }
  );
}

/**
 * Creates a complete BlockNode ready to be inserted into a BlockDocument.
 */
export function createBlockInstance(
  type: BlockType,
  parentId: string | null = null
): BlockNode {
  const def = BLOCK_DEFINITIONS_BY_TYPE.get(type);
  const id = generateBlockId(type.substring(0, 4));

  return {
    id,
    type,
    parent_id: parentId,
    children: [],
    content: def?.defaultContent ?? '',
    attributes: JSON.parse(JSON.stringify(def?.defaultAttributes || {})),
  };
}
