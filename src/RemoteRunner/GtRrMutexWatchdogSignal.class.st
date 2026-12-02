"
I am the abstract superclass of the signals emitted by a {{gtClass:GtRrMutexWatchdog}}, and carry the name of the watched monitor, e.g. 'GtRemoteRunner sharedAccess'.
My subclasses hold only strings, numbers and booleans, no live Process or Context, so that they serialize and log sensibly.
"
Class {
	#name : #GtRrMutexWatchdogSignal,
	#superclass : #GtRemoteRunnerSignal,
	#instVars : [
		'monitorName'
	],
	#category : #'RemoteRunner-Signals'
}

{ #category : #'instance creation' }
GtRrMutexWatchdogSignal class >> fromGtJsonDictionary: aDictionary [
	"Answer a signal read from aDictionary, as answered by #asGtJsonLogDictionary. The fields are read from the one-line message, then from their JSON keys where present, which keep their types and the stacks"

	| signal |
	signal := super fromGtJsonDictionary: aDictionary.
	aDictionary
		at: 'monitorName'
		ifPresent: [ :aValue | signal monitorName: aValue ].
	^ signal
]

{ #category : #converting }
GtRrMutexWatchdogSignal >> asGtJsonLogDictionary [
	^ super asGtJsonLogDictionary
		at: 'monitorName' put: monitorName;
		yourself
]

{ #category : #private }
GtRrMutexWatchdogSignal >> booleanFrom: aStringOrNil [
	"Answer the boolean in aStringOrNil, a field read from the one-line form, or nil if it is nil or empty"

	| string |
	aStringOrNil ifNil: [ ^ nil ].
	string := aStringOrNil asString trimBoth.
	string isEmpty ifTrue: [ ^ nil ].
	^ string = 'true'
]

{ #category : #initialization }
GtRrMutexWatchdogSignal >> initializeFromTimestamp: aDateAndTime andData: aCollection [
	super initializeFromTimestamp: aDateAndTime andData: aCollection.
	monitorName := aCollection at: 3
]

{ #category : #accessing }
GtRrMutexWatchdogSignal >> monitorName [
	"Answer the name of the watched monitor, e.g. 'GtRemoteRunner sharedAccess'"

	^ monitorName
]

{ #category : #accessing }
GtRrMutexWatchdogSignal >> monitorName: aString [
	monitorName := aString
]

{ #category : #private }
GtRrMutexWatchdogSignal >> numberFrom: aStringOrNil [
	"Answer the number in aStringOrNil, a field read from the one-line form, or nil if it is nil, empty, 'nil' or not a number"

	| string |
	aStringOrNil ifNil: [ ^ nil ].
	string := aStringOrNil asString trimBoth.
	(string isEmpty or: [ string = 'nil' ]) ifTrue: [ ^ nil ].
	^ [ string asNumber ] on: Error do: [ :ex | ex return: nil ]
]

{ #category : #printing }
GtRrMutexWatchdogSignal >> printOneLineContentsOn: aStream [
	super printOneLineContentsOn: aStream.
	aStream
		<< ' | ';
		<< monitorName asString
]

{ #category : #printing }
GtRrMutexWatchdogSignal >> signalTypeLabel [
	^ 'Mutex Watchdog Signal'
]
