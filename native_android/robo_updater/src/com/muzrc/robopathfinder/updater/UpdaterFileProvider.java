package com.muzrc.robopathfinder.updater;

import androidx.core.content.FileProvider;

/**
 * Custom FileProvider subclass with a dedicated authority so it never collides
 * with other libraries or Godot plugins during Android manifest merging.
 */
public class UpdaterFileProvider extends FileProvider {
}
