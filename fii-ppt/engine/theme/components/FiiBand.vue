<script setup lang="ts">
import FiiStep from './FiiStep.vue'

withDefaults(defineProps<{
  label?: string
  text?: string
  chips?: string[]
  tone?: 'purple' | 'blue' | 'teal'
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
  morph?: string
}>(), {
  tone: 'purple',
  anim: 'fade',
})
</script>

<template>
  <FiiStep
    class="fii-band"
    :class="tone !== 'purple' ? `tone-${tone}` : ''"
    :step="step"
    :anim="anim"
    :morph="morph"
  >
    <b v-if="label">{{ label }}</b>
    <span v-for="(c, i) in chips || []" :key="i" class="chip">{{ c }}</span>
    <span v-if="text">{{ text }}</span>
    <slot />
  </FiiStep>
</template>
