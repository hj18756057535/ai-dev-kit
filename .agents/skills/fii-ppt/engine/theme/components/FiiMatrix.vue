<script setup lang="ts">
withDefaults(defineProps<{
  cols?: number | string
}>(), {
  cols: 2,
})
</script>

<template>
  <div class="fii-matrix" :style="{ gridTemplateColumns: `repeat(${cols}, minmax(0, 1fr))` }">
    <slot />
  </div>
</template>
