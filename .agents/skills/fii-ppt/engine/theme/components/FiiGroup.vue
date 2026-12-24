<script setup lang="ts">
import FiiStep from './FiiStep.vue'

withDefaults(defineProps<{
  title: string
  color?: 'blue' | 'teal' | 'purple' | 'navy' | 'amber' | 'green' | 'red'
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
  morph?: string
}>(), {
  color: 'blue',
  anim: 'fade',
})
</script>

<template>
  <FiiStep
    tag="section"
    class="fii-group"
    :class="`c-${color}`"
    :step="step"
    :anim="anim"
    :morph="morph"
  >
    <h3 class="fii-group-pill">{{ title }}</h3>
    <slot />
  </FiiStep>
</template>
