<script setup lang="ts">
withDefaults(defineProps<{
  leftTitle?: string
  rightTitle?: string
}>(), {
  leftTitle: '',
  rightTitle: '',
})
</script>

<template>
  <div class="fii-app-map">
    <div v-if="leftTitle || rightTitle" class="fii-app-head">
      <b>{{ leftTitle }}</b>
      <b>{{ rightTitle }}</b>
    </div>
    <slot />
  </div>
</template>
