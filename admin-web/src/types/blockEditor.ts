export type BlockCategory = 'text' | 'media' | 'layout' | 'advanced';

export type BlockType =
  // Text
  | 'paragraph'
  | 'heading'
  | 'rich_text'
  | 'quote'
  | 'pull_quote'
  | 'list'
  | 'checklist'
  | 'code_block'
  | 'callout'
  | 'table'
  | 'divider'
  | 'spoiler'
  // Media
  | 'image'
  | 'gallery'
  | 'video'
  | 'youtube'
  | 'audio'
  | 'embed'
  // Layout
  | 'section'
  | 'columns'
  | 'column'
  | 'card_grid'
  | 'spacer'
  // Advanced
  | 'rating_card'
  | 'anime_card'
  | 'accordion'
  | 'timeline'
  | 'button';

export interface BlockResponsiveSettings {
  mobileStack?: boolean;
  hideOnMobile?: boolean;
  hideOnDesktop?: boolean;
  orderMobile?: number;
}

export interface BlockNode {
  id: string;
  type: BlockType;
  parent_id: string | null;
  children: string[];
  content?: string;
  attributes: Record<string, any>;
  responsive?: BlockResponsiveSettings;
}

export interface BlockDocument {
  schema_version: number;
  root_ids: string[];
  blocks: Record<string, BlockNode>;
}

export interface BlockDefinition {
  type: BlockType;
  label: string;
  description: string;
  category: BlockCategory;
  iconName: string;
  isContainer?: boolean;
  defaultContent?: string;
  defaultAttributes?: Record<string, any>;
}

export type ViewportMode = 'desktop' | 'tablet' | 'mobile';

export function generateBlockId(prefix = 'blk'): string {
  const ts = Date.now().toString(36);
  const rnd = Math.random().toString(36).substring(2, 7);
  return `${prefix}_${ts}_${rnd}`;
}

/**
 * Normalizes legacy flat array or v2 block documents into a canonical BlockDocument.
 * Seamlessly backwards compatible with all existing AniTrack posts.
 */
export function normalizeToBlockDocument(raw: any): BlockDocument {
  if (!raw) {
    const rootId = generateBlockId('para');
    return {
      schema_version: 2,
      root_ids: [rootId],
      blocks: {
        [rootId]: {
          id: rootId,
          type: 'paragraph',
          parent_id: null,
          children: [],
          content: '',
          attributes: {},
        },
      },
    };
  }

  // Already a v2 Document
  if (typeof raw === 'object' && !Array.isArray(raw) && raw.schema_version === 2 && raw.blocks) {
    return {
      schema_version: 2,
      root_ids: Array.isArray(raw.root_ids) ? raw.root_ids : Object.keys(raw.blocks),
      blocks: raw.blocks,
    };
  }

  // If raw is an array of blocks (v1 or flat list)
  const list = Array.isArray(raw) ? raw : [raw];
  const blocks: Record<string, BlockNode> = {};
  const root_ids: string[] = [];

  for (let i = 0; i < list.length; i++) {
    const item = list[i];
    if (!item || typeof item !== 'object') continue;

    const id = item.id || generateBlockId(`b${i}`);
    const type = (item.type || 'paragraph') as BlockType;
    const parent_id = item.parent_id || null;
    const children = Array.isArray(item.children) ? item.children : [];
    const content = item.content !== undefined ? item.content : item.text || '';

    // Merge attributes, preserving legacy fields
    const attributes: Record<string, any> = {
      ...(item.attributes || {}),
      ...(item.level !== undefined ? { level: item.level } : {}),
      ...(item.align ? { align: item.align } : {}),
      ...(item.url ? { url: item.url } : {}),
      ...(item.caption ? { caption: item.caption } : {}),
      ...(item.aspect_ratio ? { aspect_ratio: item.aspect_ratio } : {}),
      ...(item.video_id ? { video_id: item.video_id } : {}),
      ...(item.start_seconds ? { start_seconds: item.start_seconds } : {}),
      ...(item.title ? { title: item.title } : {}),
      ...(item.accent ? { accent: item.accent } : {}),
      ...(item.anime_id ? { anime_id: item.anime_id } : {}),
      ...(item.anime_title ? { anime_title: item.anime_title } : {}),
      ...(item.anime_cover ? { anime_cover: item.anime_cover } : {}),
      ...(item.anime_score ? { anime_score: item.anime_score } : {}),
      ...(item.scores ? { scores: item.scores } : {}),
    };

    blocks[id] = {
      id,
      type,
      parent_id,
      children,
      content,
      attributes,
      responsive: item.responsive || {},
    };

    if (!parent_id) {
      root_ids.push(id);
    }
  }

  if (root_ids.length === 0) {
    const fallbackId = generateBlockId('para');
    return {
      schema_version: 2,
      root_ids: [fallbackId],
      blocks: {
        [fallbackId]: {
          id: fallbackId,
          type: 'paragraph',
          parent_id: null,
          children: [],
          content: '',
          attributes: {},
        },
      },
    };
  }

  return {
    schema_version: 2,
    root_ids,
    blocks,
  };
}

/**
 * Serializes a canonical BlockDocument into a clean payload array that preserves
 * tree structure, parent_id, children, content, and rich attributes.
 */
export function serializeBlockDocument(doc: BlockDocument): any[] {
  const result: any[] = [];
  const visited = new Set<string>();

  function traverse(id: string) {
    if (visited.has(id)) return;
    visited.add(id);

    const node = doc.blocks[id];
    if (!node) return;

    // Convert node to payload item with legacy compatibility fields populated
    const item: Record<string, any> = {
      id: node.id,
      type: node.type,
      parent_id: node.parent_id,
      children: node.children || [],
      content: node.content,
      text: node.content, // Ensure legacy text field matches
      attributes: node.attributes || {},
      responsive: node.responsive || {},
    };

    // Flatten common attributes for backward-compatible consumers
    if (node.attributes) {
      if (node.attributes.level !== undefined) item.level = node.attributes.level;
      if (node.attributes.align) item.align = node.attributes.align;
      if (node.attributes.url) item.url = node.attributes.url;
      if (node.attributes.caption) item.caption = node.attributes.caption;
      if (node.attributes.aspect_ratio) item.aspect_ratio = node.attributes.aspect_ratio;
      if (node.attributes.video_id) item.video_id = node.attributes.video_id;
      if (node.attributes.title) item.title = node.attributes.title;
      if (node.attributes.accent) item.accent = node.attributes.accent;
      if (node.attributes.scores) item.scores = node.attributes.scores;
      if (node.attributes.anime_id) item.anime_id = node.attributes.anime_id;
      if (node.attributes.anime_title) item.anime_title = node.attributes.anime_title;
      if (node.attributes.anime_cover) item.anime_cover = node.attributes.anime_cover;
    }

    result.push(item);

    for (const childId of node.children || []) {
      traverse(childId);
    }
  }

  for (const rootId of doc.root_ids) {
    traverse(rootId);
  }

  // Ensure any orphaned blocks are preserved
  for (const blockId of Object.keys(doc.blocks)) {
    if (!visited.has(blockId)) {
      traverse(blockId);
    }
  }

  return result;
}
