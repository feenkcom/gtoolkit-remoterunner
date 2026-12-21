"
I log a report of {{gtClass:GtRrProcessRegistry}} at image resume: the processes suspended early in the startup, see {{gtMethod:GtRrProcessRegistry>>#suspendAll}}, and the processes and promises terminated and cancelled once Delay runs, see {{gtMethod:GtRrProcessRegistry>>#terminateSuspended}}.
I keep the phase and a one-line summary of the report as strings, so that I can be read back from the logs.
"
Class {
	#name : #GtRrProcessRegistrySignal,
	#superclass : #GtRemoteRunnerSignal,
	#instVars : [
		'phase',
		'summary'
	],
	#category : #'RemoteRunner-Signals'
}

{ #category : #'instance creation' }
GtRrProcessRegistrySignal class >> fromGtJsonDictionary: aDictionary [
	| signal |
	signal := super fromGtJsonDictionary: aDictionary.
	aDictionary
		at: 'phase' ifPresent: [:aValue | signal phase: aValue];
		at: 'summary' ifPresent: [:aValue | signal summary: aValue].
	^signal
]

{ #category : #'instance creation' }
GtRrProcessRegistrySignal class >> phase: aString report: aReport [
	^(self new)
		phase: aString;
		summary: aReport summary;
		yourself
]

{ #category : #converting }
GtRrProcessRegistrySignal >> asGtJsonLogDictionary [
	^(super asGtJsonLogDictionary)
		at: 'phase' put: phase;
		at: 'summary' put: summary;
		yourself
]

{ #category : #initialization }
GtRrProcessRegistrySignal >> initializeFromTimestamp: aDateAndTime andData: aCollection [
	super initializeFromTimestamp: aDateAndTime andData: aCollection.
	phase := aCollection at: 3.
	summary := aCollection at: 4
]

{ #category : #accessing }
GtRrProcessRegistrySignal >> phase [
	"Answer which phase of stopping the saved work is reported, e.g. 'Suspended at startup'"
	^phase
]

{ #category : #accessing }
GtRrProcessRegistrySignal >> phase: aString [
	phase := aString
]

{ #category : #printing }
GtRrProcessRegistrySignal >> printOneLineContentsOn: aStream [
	super printOneLineContentsOn: aStream.
	aStream
		<< ' | ';
		<< phase asString;
		<< ' | ';
		<< summary asString
]

{ #category : #printing }
GtRrProcessRegistrySignal >> signalTypeLabel [
	^'Process Registry Signal'
]

{ #category : #accessing }
GtRrProcessRegistrySignal >> summary [
	"Answer the one-line summary of the report, see GtRrProcessRegistryTerminationReport>>#summary"
	^summary
]

{ #category : #accessing }
GtRrProcessRegistrySignal >> summary: aString [
	summary := aString
]
