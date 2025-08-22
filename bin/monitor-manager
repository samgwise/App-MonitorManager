#! /usr/bin/env raku

use lib 'lib';
use App::MonitorManager::Monitor;

multi sub MAIN('list') {
    # List connected displays and key information as a popup notification
    my @displays = get-displays();
    my @connected = @displays.grep(*.connected);
    my @active = @displays.grep(*.active);
    
    my $message = "Connected displays: {+@connected}\nActive displays: {+@active}\n\n";
    
    for @connected -> $display {
        $message ~= $display.Str ~ "\n";
        if $display.available-modes {
            $message ~= "  Available modes: {$display.available-modes.join(', ')}\n";
        }
        if $display.preferred-mode {
            $message ~= "  Preferred: {$display.preferred-mode}\n";
        }
        $message ~= "\n";
    }
    
    send-notification("Monitor Status", $message);
    say $message;
}

multi sub MAIN('refresh') {
    # Refresh the current configuration, in case of any drop outs
    say "Refreshing monitor configuration...";
    
    if refresh-config() {
        say "✓ Monitor configuration refreshed successfully";
        send-notification("Monitor Manager", "Configuration refreshed successfully", 'normal');
    } else {
        say "✗ Failed to refresh monitor configuration";
        send-notification("Monitor Manager", "Failed to refresh configuration", 'critical');
    }
}

multi sub MAIN('multi') {
    # Configure and update for multi-monitor split setup
    # Each monitor running at native resolution
    my @connected = get-connected-displays();
    
    if @connected < 2 {
        say "✗ Need at least 2 connected displays for multi-monitor setup";
        send-notification("Monitor Manager", "Need at least 2 connected displays", 'critical');
        return;
    }
    
    say "Setting up multi-monitor configuration for {@connected.elems} displays...";
    
    if set-multi-monitor-config() {
        say "✓ Multi-monitor setup completed successfully";
        send-notification("Monitor Manager", "Multi-monitor setup completed", 'normal');
    } else {
        say "✗ Failed to setup multi-monitor configuration";
        send-notification("Monitor Manager", "Multi-monitor setup failed", 'critical');
    }
}

multi sub MAIN('mirror') {
    # Configure and update for duplicated displays
    # Optimised for the lowest resolution display
    my @connected = get-connected-displays();
    
    if @connected < 2 {
        say "✗ Need at least 2 connected displays for mirror setup";
        send-notification("Monitor Manager", "Need at least 2 connected displays", 'critical');
        return;
    }
    
    say "Setting up mirror configuration for {@connected.elems} displays...";
    
    if set-mirror-config() {
        say "✓ Mirror setup completed successfully";
        send-notification("Monitor Manager", "Mirror setup completed", 'normal');
    } else {
        say "✗ Failed to setup mirror configuration";
        send-notification("Monitor Manager", "Mirror setup failed", 'critical');
    }
}

multi sub MAIN('mono') {
    # Configure and update for an individual display
    # laptop display will be primary
    my @connected = get-connected-displays();
    
    if @connected == 0 {
        say "✗ No connected displays found";
        send-notification("Monitor Manager", "No connected displays found", 'critical');
        return;
    }
    
    say "Setting up mono (single display) configuration...";
    
    if set-mono-config() {
        say "✓ Mono setup completed successfully";
        send-notification("Monitor Manager", "Single display setup completed", 'normal');
    } else {
        say "✗ Failed to setup mono configuration";
        send-notification("Monitor Manager", "Single display setup failed", 'critical');
    }
}

multi sub MAIN() {
    # Show usage information
    say q:to/USAGE/;
        Monitor Manager - A Raku-based display configuration tool
        
        Usage:
            monitor-manager.raku <mode>
        
        Modes:
            list     - List connected displays and their information
            refresh  - Refresh the current monitor configuration
            multi    - Setup multi-monitor split configuration
            mirror   - Setup mirrored display configuration
            mono     - Setup single display configuration (laptop primary)
        
        Examples:
            monitor-manager.raku list
            monitor-manager.raku multi
            monitor-manager.raku mirror
        USAGE
}
