<script setup lang="ts">
import FiiStep from './FiiStep.vue'

withDefaults(defineProps<{
  title: string
  subtitle?: string
  color?: 'blue' | 'teal' | 'purple' | 'navy'
  compact?: boolean
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
  morph?: string
}>(), {
  color: 'blue',
  compact: false,
  anim: 'fade',
})
</script>

<template>
  <FiiStep
    tag="section"
    class="fii-panel-box"
    :class="[`c-${color}`, { compact }]"
    :step="step"
    :anim="anim"
    :morph="morph"
  >
    <div class="fii-panel-head">
      <b>{{ title }}</b>
      <span v-if="subtitle">{{ subtitle }}</span>
    </div>
    <slot />
  </FiiStep>
</template>
