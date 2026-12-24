<script setup lang="ts">
import { computed } from 'vue'
import FiiStep from './FiiStep.vue'

const props = withDefaults(defineProps<{
  title?: string
  desc?: string
  meta?: string
  compact?: boolean
  color?: 'blue' | 'teal' | 'purple' | 'navy' | 'amber' | 'green' | 'red'
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
  morph?: string
}>(), {
  compact: false,
  color: 'blue',
  anim: 'fade',
})

const descLines = computed(() => (props.desc || '').split(/\\n|\n/).filter(Boolean))
</script>

<template>
  <FiiStep
    tag="section"
    class="fii-card"
    :class="[`c-${color}`, { compact }]"
    :step="step"
    :anim="anim"
    :morph="morph"
  >
    <h3 v-if="title">{{ title }}</h3>
    <p v-if="descLines.length">
      <template v-for="(line, i) in descLines" :key="i">
        <br v-if="i > 0">{{ line }}
      </template>
    </p>
    <slot />
    <div v-if="meta" class="fii-card-meta">{{ meta }}</div>
  </FiiStep>
</template>
