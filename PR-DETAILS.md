## Overview

This PR introduces the badge-oracle contract, providing a decentralized oracle system for off-chain data feeds with consensus-based aggregation, reputation tracking, and data freshness validation.

## Changes

### New Contract: badge-oracle

A robust oracle system for bringing off-chain data on-chain:

**Oracle Management**
- Trusted oracle registry with authorization
- Oracle reputation scoring system
- Active/inactive status tracking
- Submission and success statistics per oracle
- Owner-controlled oracle addition and revocation

**Data Submission**
- Submit off-chain data with key-value pairs
- Support for multiple data types
- Automatic submission tracking and indexing
- Timestamped submissions for freshness validation
- Support up to 100 submissions per oracle

**Consensus Mechanism**
- Multi-oracle confirmation system (default: 3 confirmations)
- Prevents self-confirmation by submitting oracle
- Duplicate confirmation prevention
- Automatic data aggregation upon reaching consensus
- Confirmation tracking with timestamps

**Data Aggregation**
- Consensus-based data updates
- Track update count and consensus count
- Maintain current value with last update timestamp
- Data key indexing for quick lookups
- Historical submission tracking per data key

**Data Freshness**
- Configurable maximum data age (default: ~1 day)
- Automatic staleness detection
- Freshness validation for critical data
- Block height-based timestamp tracking

**Configuration**
- Adjustable minimum confirmation requirements
- Configurable data age thresholds
- Owner-controlled parameter updates

## Technical Details

- **Lines of Code**: 299
- **Functions**: 17 (7 public, 10 read-only)
- **Data Maps**: 6 (trusted-oracles, data-submissions, aggregated-data, submission-confirmations, oracle-submissions, data-key-submissions)
- **Default Confirmations**: 3 oracles required
- **Default Max Age**: 144 blocks (~1 day)
- **Maximum Submissions**: 100 per oracle, 50 per data key

## Testing

Contract passes Clarinet syntax validation with standard warnings for unchecked data (expected for oracle management and data submission functions).

## Security Considerations

- Trusted oracle system prevents unauthorized data submission
- Reputation tracking enables oracle performance monitoring
- Consensus mechanism prevents single-oracle manipulation
- Duplicate confirmation prevention
- Self-confirmation blocking ensures external validation
- Freshness validation prevents stale data usage
- Owner-only configuration prevents parameter tampering
