<script setup lang="ts">
withDefaults(defineProps<{
  cols?: number | string
}>(), {
  cols: 3,
})
</script>

<template>
  <div
    class="fii-groups"
    :class="`cols-${cols}`"
    :style="{ gridTemplateColumns: `repeat(${cols}, minmax(0, 1fr))` }"
  >
    <slot />
  </div>
</template>
