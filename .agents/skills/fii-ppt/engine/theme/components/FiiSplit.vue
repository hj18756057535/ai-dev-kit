<script setup lang="ts">
withDefaults(defineProps<{
  ratio?: '50-50' | '60-40' | '40-60'
}>(), {
  ratio: '50-50',
})
</script>

<template>
  <div class="fii-split" :class="ratio !== '50-50' ? `ratio-${ratio}` : ''">
    <slot />
  </div>
</template>
