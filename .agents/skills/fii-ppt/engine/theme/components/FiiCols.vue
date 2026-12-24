<script setup lang="ts">
import FiiStep from './FiiStep.vue'

withDefaults(defineProps<{
  cols?: number | string
  step?: number | string
  anim?: 'fade' | 'fly-up' | 'wipe'
  morph?: string
}>(), {
  cols: 3,
  anim: 'fade',
})
</script>

<template>
  <FiiStep class="fii-cols" :class="`fii-cols-${cols}`" :step="step" :anim="anim" :morph="morph">
    <slot />
  </FiiStep>
</template>
