import { BlockDocument, BlockNode, BlockType, generateBlockId } from '../types/blockEditor';
import { createBlockInstance } from './blockRegistry';

/**
 * Checks if targetId is an ancestor of candidateId (to prevent cycles).
 */
export function isDescendantOf(
  doc: BlockDocument,
  candidateId: string,
  targetId: string
): boolean {
  if (candidateId === targetId) return true;
  let current: BlockNode | undefined = doc.blocks[candidateId];
  while (current && current.parent_id) {
    if (current.parent_id === targetId) return true;
    current = doc.blocks[current.parent_id];
  }
  return false;
}

/**
 * Inserts a new block or existing block into the document at a given target position.
 */
export function insertBlockAt(
  doc: BlockDocument,
  block: BlockNode,
  targetParentId: string | null,
  targetIndex?: number
): BlockDocument {
  const newBlocks = { ...doc.blocks, [block.id]: { ...block, parent_id: targetParentId } };
  let newRootIds = [...doc.root_ids];

  if (targetParentId === null) {
    const idx = targetIndex !== undefined && targetIndex >= 0 ? targetIndex : newRootIds.length;
    newRootIds.splice(idx, 0, block.id);
  } else {
    const parent = newBlocks[targetParentId];
    if (parent) {
      const childList = [...(parent.children || [])];
      const idx = targetIndex !== undefined && targetIndex >= 0 ? targetIndex : childList.length;
      childList.splice(idx, 0, block.id);
      newBlocks[targetParentId] = {
        ...parent,
        children: childList,
      };
    }
  }

  return {
    ...doc,
    root_ids: newRootIds,
    blocks: newBlocks,
  };
}

/**
 * Moves a block to a new parent or reorders it within its current container.
 */
export function moveBlock(
  doc: BlockDocument,
  blockId: string,
  newParentId: string | null,
  targetIndex: number
): BlockDocument {
  const node = doc.blocks[blockId];
  if (!node) return doc;

  // Prevent moving a container into itself or its own descendants
  if (newParentId && isDescendantOf(doc, newParentId, blockId)) {
    return doc;
  }

  // 1. Remove from previous parent or root_ids
  const oldParentId = node.parent_id;
  let newRootIds = [...doc.root_ids];
  const newBlocks = { ...doc.blocks };

  if (oldParentId === null) {
    newRootIds = newRootIds.filter((id) => id !== blockId);
  } else if (newBlocks[oldParentId]) {
    newBlocks[oldParentId] = {
      ...newBlocks[oldParentId],
      children: (newBlocks[oldParentId].children || []).filter((id) => id !== blockId),
    };
  }

  // 2. Insert into new location
  const updatedNode = { ...node, parent_id: newParentId };
  newBlocks[blockId] = updatedNode;

  if (newParentId === null) {
    const clampedIndex = Math.max(0, Math.min(targetIndex, newRootIds.length));
    newRootIds.splice(clampedIndex, 0, blockId);
  } else if (newBlocks[newParentId]) {
    const parentChildren = [...(newBlocks[newParentId].children || [])];
    const clampedIndex = Math.max(0, Math.min(targetIndex, parentChildren.length));
    parentChildren.splice(clampedIndex, 0, blockId);
    newBlocks[newParentId] = {
      ...newBlocks[newParentId],
      children: parentChildren,
    };
  }

  return {
    ...doc,
    root_ids: newRootIds,
    blocks: newBlocks,
  };
}

/**
 * Reorders a block up or down among its siblings.
 */
export function moveBlockSibling(
  doc: BlockDocument,
  blockId: string,
  direction: 'up' | 'down'
): BlockDocument {
  const node = doc.blocks[blockId];
  if (!node) return doc;

  const parentId = node.parent_id;
  if (parentId === null) {
    const idx = doc.root_ids.indexOf(blockId);
    if (idx < 0) return doc;
    const targetIdx = direction === 'up' ? idx - 1 : idx + 1;
    if (targetIdx < 0 || targetIdx >= doc.root_ids.length) return doc;
    return moveBlock(doc, blockId, null, targetIdx);
  } else {
    const parent = doc.blocks[parentId];
    if (!parent) return doc;
    const children = parent.children || [];
    const idx = children.indexOf(blockId);
    if (idx < 0) return doc;
    const targetIdx = direction === 'up' ? idx - 1 : idx + 1;
    if (targetIdx < 0 || targetIdx >= children.length) return doc;
    return moveBlock(doc, blockId, parentId, targetIdx);
  }
}

/**
 * Deletes a block and recursively removes all of its children.
 */
export function deleteBlock(doc: BlockDocument, blockId: string): BlockDocument {
  const node = doc.blocks[blockId];
  if (!node) return doc;

  const newBlocks = { ...doc.blocks };
  const toDelete = new Set<string>();

  function collect(id: string) {
    toDelete.add(id);
    const curr = newBlocks[id];
    if (curr && curr.children) {
      for (const childId of curr.children) {
        collect(childId);
      }
    }
  }
  collect(blockId);

  // Remove from parent's children or root_ids
  let newRootIds = doc.root_ids.filter((id) => !toDelete.has(id));
  if (node.parent_id && newBlocks[node.parent_id]) {
    newBlocks[node.parent_id] = {
      ...newBlocks[node.parent_id],
      children: (newBlocks[node.parent_id].children || []).filter((id) => !toDelete.has(id)),
    };
  }

  for (const id of toDelete) {
    delete newBlocks[id];
  }

  // Ensure document always has at least one paragraph
  if (newRootIds.length === 0) {
    const fallback = createBlockInstance('paragraph');
    newBlocks[fallback.id] = fallback;
    newRootIds = [fallback.id];
  }

  return {
    ...doc,
    root_ids: newRootIds,
    blocks: newBlocks,
  };
}

/**
 * Deep duplicates a block and all its descendant children.
 */
export function duplicateBlock(doc: BlockDocument, blockId: string): { newDoc: BlockDocument; newBlockId: string } {
  const node = doc.blocks[blockId];
  if (!node) return { newDoc: doc, newBlockId: blockId };

  const idMap = new Map<string, string>();

  function cloneNode(origId: string, parentId: string | null): BlockNode {
    const orig = doc.blocks[origId];
    const newId = generateBlockId(orig.type);
    idMap.set(origId, newId);

    const clonedChildren: string[] = [];
    if (orig.children && orig.children.length > 0) {
      for (const childId of orig.children) {
        const clonedChild = cloneNode(childId, newId);
        clonedChildren.push(clonedChild.id);
      }
    }

    return {
      id: newId,
      type: orig.type,
      parent_id: parentId,
      children: clonedChildren,
      content: orig.content,
      attributes: JSON.parse(JSON.stringify(orig.attributes || {})),
      responsive: orig.responsive ? JSON.parse(JSON.stringify(orig.responsive)) : undefined,
    };
  }

  const clonedRoot = cloneNode(blockId, node.parent_id);

  // Collect all newly cloned blocks
  const newBlocks = { ...doc.blocks };
  function register(b: BlockNode) {
    newBlocks[b.id] = b;
    for (const childId of b.children) {
      // already registered in recursive clone
    }
  }

  // Insert clonedRoot right after original sibling index
  let targetIndex = 0;
  if (node.parent_id === null) {
    const origIdx = doc.root_ids.indexOf(blockId);
    targetIndex = origIdx >= 0 ? origIdx + 1 : doc.root_ids.length;
  } else {
    const parent = doc.blocks[node.parent_id];
    const origIdx = (parent?.children || []).indexOf(blockId);
    targetIndex = origIdx >= 0 ? origIdx + 1 : (parent?.children?.length || 0);
  }

  let finalDoc: BlockDocument = {
    ...doc,
    blocks: newBlocks,
  };

  // Traverse cloned tree into finalDoc.blocks
  function putTree(bId: string) {
    // Already in memory, just make sure
  }

  finalDoc = insertBlockAt(finalDoc, clonedRoot, node.parent_id, targetIndex);

  return {
    newDoc: finalDoc,
    newBlockId: clonedRoot.id,
  };
}

/**
 * Updates a block's content, attributes, or responsive settings.
 */
export function updateBlock(
  doc: BlockDocument,
  blockId: string,
  patch: Partial<Pick<BlockNode, 'content' | 'attributes' | 'responsive'>>
): BlockDocument {
  const node = doc.blocks[blockId];
  if (!node) return doc;

  return {
    ...doc,
    blocks: {
      ...doc.blocks,
      [blockId]: {
        ...node,
        ...(patch.content !== undefined ? { content: patch.content } : {}),
        ...(patch.attributes !== undefined
          ? { attributes: { ...node.attributes, ...patch.attributes } }
          : {}),
        ...(patch.responsive !== undefined
          ? { responsive: { ...node.responsive, ...patch.responsive } }
          : {}),
      },
    },
  };
}

/**
 * Creates a complete Columns container with pre-scaffolded Column slot blocks.
 */
export function createColumnsWithSlots(
  columnCount: number = 2,
  ratio?: string
): { columnsBlock: BlockNode; slotBlocks: BlockNode[] } {
  const count = Math.max(2, Math.min(columnCount, 6));
  const columnsId = generateBlockId('cols');

  const defaultRatio =
    ratio ||
    (count === 2
      ? '50-50'
      : count === 3
      ? '33-33-33'
      : count === 4
      ? '25-25-25-25'
      : 'equal');

  const slotBlocks: BlockNode[] = [];
  const childIds: string[] = [];

  for (let i = 0; i < count; i++) {
    const slotId = generateBlockId(`col${i + 1}`);
    childIds.push(slotId);
    slotBlocks.push({
      id: slotId,
      type: 'column',
      parent_id: columnsId,
      children: [],
      content: '',
      attributes: {
        columnIndex: i,
        widthPercent: Math.round(100 / count),
      },
    });
  }

  const columnsBlock: BlockNode = {
    id: columnsId,
    type: 'columns',
    parent_id: null,
    children: childIds,
    content: '',
    attributes: {
      columns_count: count,
      ratio: defaultRatio,
      gap: 'gap-4',
      responsiveStack: true,
      alignItems: 'stretch',
    },
    responsive: {
      mobileStack: true,
    },
  };

  return { columnsBlock, slotBlocks };
}

/**
 * Inserts a columns container with pre-scaffolded column slots into a BlockDocument.
 */
export function insertColumnsWithSlots(
  doc: BlockDocument,
  columnCount: number = 2,
  ratio?: string,
  targetParentId: string | null = null,
  targetIndex?: number
): { newDoc: BlockDocument; columnsId: string } {
  const { columnsBlock, slotBlocks } = createColumnsWithSlots(columnCount, ratio);

  // 1. Add all slot blocks to doc.blocks
  const newBlocks = { ...doc.blocks };
  for (const slot of slotBlocks) {
    newBlocks[slot.id] = slot;
  }

  // 2. Insert columnsBlock into doc
  let updatedDoc: BlockDocument = {
    ...doc,
    blocks: newBlocks,
  };

  updatedDoc = insertBlockAt(updatedDoc, columnsBlock, targetParentId, targetIndex);

  return { newDoc: updatedDoc, columnsId: columnsBlock.id };
}

/**
 * Changes the number of columns in an existing Columns block.
 * Gracefully preserves all children blocks if decreasing column count.
 */
export function setColumnsCount(
  doc: BlockDocument,
  columnsId: string,
  newCount: number
): BlockDocument {
  const node = doc.blocks[columnsId];
  if (!node || node.type !== 'columns') return doc;

  const count = Math.max(2, Math.min(newCount, 6));
  const currentSlots = [...(node.children || [])];
  const newBlocks = { ...doc.blocks };

  if (count === currentSlots.length) return doc;

  if (count > currentSlots.length) {
    // Add new column slots
    const addedSlots: string[] = [];
    for (let i = currentSlots.length; i < count; i++) {
      const slotId = generateBlockId(`col${i + 1}`);
      addedSlots.push(slotId);
      newBlocks[slotId] = {
        id: slotId,
        type: 'column',
        parent_id: columnsId,
        children: [],
        content: '',
        attributes: {
          columnIndex: i,
          widthPercent: Math.round(100 / count),
        },
      };
    }

    const updatedChildren = [...currentSlots, ...addedSlots];
    const defaultRatio =
      count === 2
        ? '50-50'
        : count === 3
        ? '33-33-33'
        : count === 4
        ? '25-25-25-25'
        : 'equal';

    newBlocks[columnsId] = {
      ...node,
      children: updatedChildren,
      attributes: {
        ...node.attributes,
        columns_count: count,
        ratio: defaultRatio,
      },
    };
  } else {
    // Decreasing column count: merge contents from deleted slots into the last surviving slot!
    const survivingSlots = currentSlots.slice(0, count);
    const removedSlots = currentSlots.slice(count);
    const lastSurvivingSlotId = survivingSlots[survivingSlots.length - 1];

    if (lastSurvivingSlotId && newBlocks[lastSurvivingSlotId]) {
      const orphanedChildren: string[] = [];
      for (const removedId of removedSlots) {
        const removedSlot = newBlocks[removedId];
        if (removedSlot && removedSlot.children) {
          orphanedChildren.push(...removedSlot.children);
          for (const orphanId of removedSlot.children) {
            if (newBlocks[orphanId]) {
              newBlocks[orphanId] = { ...newBlocks[orphanId], parent_id: lastSurvivingSlotId };
            }
          }
        }
        delete newBlocks[removedId];
      }

      newBlocks[lastSurvivingSlotId] = {
        ...newBlocks[lastSurvivingSlotId],
        children: [...(newBlocks[lastSurvivingSlotId].children || []), ...orphanedChildren],
      };
    }

    const defaultRatio =
      count === 2
        ? '50-50'
        : count === 3
        ? '33-33-33'
        : count === 4
        ? '25-25-25-25'
        : 'equal';

    newBlocks[columnsId] = {
      ...node,
      children: survivingSlots,
      attributes: {
        ...node.attributes,
        columns_count: count,
        ratio: defaultRatio,
      },
    };
  }

  return {
    ...doc,
    blocks: newBlocks,
  };
}

/**
 * Wraps an existing block into Column 1 of a new Columns container,
 * leaving Column 2 (or more) empty and ready for side-by-side content!
 */
export function wrapBlockInColumns(
  doc: BlockDocument,
  blockId: string,
  columnCount: number = 2
): { newDoc: BlockDocument; columnsId: string } {
  const node = doc.blocks[blockId];
  if (!node) return { newDoc: doc, columnsId: blockId };

  // Generate columns container and slots
  const count = Math.max(2, Math.min(columnCount, 6));
  const { columnsBlock, slotBlocks } = createColumnsWithSlots(count);
  const firstSlot = slotBlocks[0];

  // Find index and parent of original block
  const parentId = node.parent_id;
  let targetIndex = 0;
  if (parentId === null) {
    targetIndex = doc.root_ids.indexOf(blockId);
  } else {
    const parent = doc.blocks[parentId];
    targetIndex = (parent?.children || []).indexOf(blockId);
  }

  // Put original node inside firstSlot
  const updatedOriginalNode: BlockNode = {
    ...node,
    parent_id: firstSlot.id,
  };
  const updatedFirstSlot: BlockNode = {
    ...firstSlot,
    children: [node.id],
  };

  const newBlocks = { ...doc.blocks };
  newBlocks[node.id] = updatedOriginalNode;
  newBlocks[updatedFirstSlot.id] = updatedFirstSlot;
  for (let i = 1; i < slotBlocks.length; i++) {
    newBlocks[slotBlocks[i].id] = slotBlocks[i];
  }
  newBlocks[columnsBlock.id] = {
    ...columnsBlock,
    parent_id: parentId,
  };

  // Replace blockId with columnsBlock.id in parent or root_ids
  let newRootIds = [...doc.root_ids];
  if (parentId === null) {
    newRootIds = newRootIds.map((id) => (id === blockId ? columnsBlock.id : id));
  } else if (newBlocks[parentId]) {
    newBlocks[parentId] = {
      ...newBlocks[parentId],
      children: (newBlocks[parentId].children || []).map((id) =>
        id === blockId ? columnsBlock.id : id
      ),
    };
  }

  return {
    newDoc: {
      ...doc,
      root_ids: newRootIds,
      blocks: newBlocks,
    },
    columnsId: columnsBlock.id,
  };
}
