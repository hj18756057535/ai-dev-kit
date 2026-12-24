<script setup lang="ts">
import FiiStep from './FiiStep.vue'

export interface ArchChip {
  text: string
  hi?: boolean
}

export interface ArchLayer {
  label: string
  tone?: 'navy' | 'core' | 'teal' | 'biz' | 'infra'
  chips: (string | ArchChip)[]
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
  morph?: string
}

export interface ArchSideItem {
  text: string
  sub?: string
}

withDefaults(defineProps<{
  layers: ArchLayer[]
  bottomLayers?: ArchLayer[]
  sideTitle?: string
  sideSub?: string
  sideItems?: (string | ArchSideItem)[]
  sideStep?: number | string
  sideAnim?: 'fade' | 'fly-up' | 'wipe'
}>(), {
  bottomLayers: () => [],
  sideAnim: 'fade',
})

function chipText(c: string | ArchChip) {
  return typeof c === 'string' ? c : c.text
}
function chipHi(c: string | ArchChip) {
  return typeof c !== 'string' && Boolean(c.hi)
}
</script>

<template>
  <div class="fii-arch">
    <div class="fii-arch-top" :class="{ 'no-side': !sideTitle }">
      <div class="fii-arch-layers">
        <FiiStep
          v-for="(layer, idx) in layers"
          :key="idx"
          class="fii-arch-layer"
          :class="layer.tone ? `tone-${layer.tone}` : ''"
          :step="layer.step"
          :anim="layer.anim || 'fade'"
          :morph="layer.morph"
        >
          <b>{{ layer.label }}</b>
          <div class="chips">
            <span v-for="(chip, ci) in layer.chips" :key="ci" :class="{ hi: chipHi(chip) }">
              {{ chipText(chip) }}
            </span>
          </div>
        </FiiStep>
      </div>

      <FiiStep
        v-if="sideTitle"
        class="fii-arch-side"
        :step="sideStep"
        :anim="sideAnim"
      >
        <b>
          {{ sideTitle }}
          <small v-if="sideSub">{{ sideSub }}</small>
        </b>
        <ul>
          <li v-for="(it, idx) in sideItems || []" :key="idx">
            {{ typeof it === 'string' ? it : it.text }}
            <small v-if="typeof it !== 'string' && it.sub">{{ it.sub }}</small>
          </li>
        </ul>
      </FiiStep>
    </div>

    <FiiStep
      v-for="(layer, idx) in bottomLayers"
      :key="`b-${idx}`"
      class="fii-arch-layer"
      :class="layer.tone ? `tone-${layer.tone}` : ''"
      :step="layer.step"
      :anim="layer.anim || 'fade'"
      :morph="layer.morph"
    >
      <b>{{ layer.label }}</b>
      <div class="chips">
        <span v-for="(chip, ci) in layer.chips" :key="ci" :class="{ hi: chipHi(chip) }">
          {{ chipText(chip) }}
        </span>
      </div>
    </FiiStep>

    <slot />
  </div>
</template>
